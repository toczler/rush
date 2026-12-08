// Bot lap times of all cars on all fixed tracks (balancing: every car should win at least one track).
// The bot follows the centre line (same driving as the test bot in the browser) with the real physics (physik.js).
// Usage:  node werkzeuge/bot_zeiten.js [trackId ...]      without arguments: all fixed tracks
// Output: length, smallest corner radius, validity, gravel share and the time of lap 2 per car.
'use strict';
const path = require('path');
const T = require('../referenz/strecken.js');
const P = require('../referenz/physik.js');

const DT = 1/120;

function kurvenradius(tr){
  const p = tr.pts, n = p.length; let min = Infinity;
  for(let i = 0; i < n; i++){
    const a = p[(i-3+n)%n], b = p[i], c = p[(i+3)%n];
    let da = Math.abs(Math.atan2(c.y-b.y, c.x-b.x) - Math.atan2(b.y-a.y, b.x-a.x)); if(da > Math.PI) da = 2*Math.PI - da;
    if(da > 1e-6) min = Math.min(min, 3*tr.step/da);
  }
  return min;
}

// one run: lap times (s) or null if the bot does not get through
function botFahrt(tr, auto, runden = 2, maxZeit = 240){
  const phys = P.physFuer(auto), st = tr.start;
  const car = { x:st.x - st.tx*45, y:st.y - st.ty*45, ang:Math.atan2(st.ty, st.tx), vx:0, vy:0, angVel:0, vF:0, grass:false, belag:0 };
  P.untergrund(car, tr);
  const p = tr.pts, n = p.length;
  let zeit = 0, rundeStart = 0, cp = 0; const zeiten = [];
  while(zeit < maxZeit && zeiten.length < runden){
    let bi = 0, bd = Infinity;
    for(let i = 0; i < n; i++){ const dx = p[i].x - car.x, dy = p[i].y - car.y, d = dx*dx + dy*dy; if(d < bd){ bd = d; bi = i; } }
    const z = p[(bi + 14) % n];
    let da = Math.atan2(z.y - car.y, z.x - car.x) - car.ang;
    while(da > Math.PI) da -= 2*Math.PI; while(da < -Math.PI) da += 2*Math.PI;
    const sp = Math.hypot(car.vx, car.vy);
    const inp = { up:Math.abs(da) < 0.35 || sp < 150, down:Math.abs(da) > 0.6 && sp > 200, left:da < -0.05, right:da > 0.05, hand:false };
    const px = car.x, py = car.y;
    P.schritt(car, inp, phys, tr, DT);
    zeit += DT;
    if(cp < tr.cps.length){ if(T.crossGate(px, py, car.x, car.y, tr.cps[cp]) >= 0) cp++; }
    else if(T.crossGate(px, py, car.x, car.y, tr.start) >= 0){ zeiten.push(zeit - rundeStart); rundeStart = zeit; cp = 0; }
  }
  return zeiten.length >= runden ? zeiten : null;
}

function auswerten(id, tr){
  const schotter = tr.belag ? tr.belag.reduce((a, b) => a + (b === 1), 0) / tr.belag.length : 0;
  const zeiten = P.AUTOS.map(a => { const z = botFahrt(tr, a); return z ? z[z.length - 1] : Infinity; });
  const best = Math.min(...zeiten);
  const sieger = P.AUTOS[zeiten.indexOf(best)].id;
  const zellen = zeiten.map((z, i) => (z === Infinity ? '  —   ' : z.toFixed(2).padStart(6)) + (z === best ? '*' : ' '));
  console.log(`${id.padEnd(16)} ${String(Math.round(tr.total)).padStart(6)} px  r≥${Math.round(kurvenradius(tr)).toString().padStart(3)}  ${T.validTrack(tr, 1) ? (T.validTrack(tr) ? 'gültig ' : 'eng ok  ') : 'ÜBERLAPP'}  Schotter ${String(Math.round(schotter*100)).padStart(3)} %  ${zellen.join(' ')}  → ${sieger}`);
  return { id, sieger, zeiten };
}

if(require.main === module){
  const wahl = process.argv.slice(2);
  console.log(`${'Strecke'.padEnd(16)} ${'Länge'.padStart(9)}  ${'Radius'.padEnd(6)} ${'Prüfung'.padEnd(8)} ${'Untergrund'.padEnd(13)} ${P.AUTOS.map(a => a.name.padStart(7)).join('')}`);
  const sieger = {};
  for(const def of T.FEST){
    if(wahl.length && !wahl.includes(def.id)) continue;
    const tr = T.addGates(T.buildDef(def));
    const e = auswerten(def.id, tr);
    sieger[e.sieger] = (sieger[e.sieger] || 0) + 1;
  }
  console.log('\nSiege je Auto:', P.AUTOS.map(a => `${a.name} ${sieger[a.id] || 0}`).join(', '));
}
module.exports = { botFahrt, kurvenradius, auswerten };
