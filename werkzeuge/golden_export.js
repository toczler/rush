// Generates comparison data from the JS physics (referenz/) for the Godot test (godot/skripte/physik_test.gd).
// Usage: node werkzeuge/golden_export.js   -> godot/testdaten/faelle.json
// Per case: track, car, tuning, driving style (bot | zufall | auslauf), state every 60 steps, lap times.
'use strict';
const fs = require('fs');
const path = require('path');
const T = require('../referenz/strecken.js');
const P = require('../referenz/physik.js');

const DT = 1/120;
const SD = path.join(__dirname, '../godot/daten/strecken');

function laden(datei){
  const j = JSON.parse(fs.readFileSync(path.join(SD, datei + '.json'), 'utf8'));
  const tr = T.fromFlat(j.pts);
  if(j.belag) T.belagAusLaeufen(tr, j.belag);
  T.breiteSetzen(tr, j.breite);
  if(j.objekte) tr.objekte = j.objekte;
  return T.addGates(tr);
}

function mulberry(seed){ return T.mulberry32(seed); }
// number bit-exact as hex (8 bytes, little endian), because Godot's JSON parser does not read decimals exactly
const _f = new Float64Array(1), _b = new Uint8Array(_f.buffer);
function hx(v){ _f[0] = v; return Buffer.from(_b).toString('hex'); }
const hxa = a => a.map(v => typeof v === 'number' ? hx(v) : v);
const hxo = o => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, typeof v === 'number' ? hx(v) : v]));

const zustand = c => [hx(c.x), hx(c.y), hx(c.ang), hx(c.vx), hx(c.vy), hx(c.angVel), hx(c.vF), c.grass ? 1 : 0, c.belag, c.braking ? 1 : 0];

function fahrt(datei, autoId, tuning, art, seed, schritte){
  const tr = laden(datei), auto = P.autoVon(autoId), phys = P.physFuer(auto, tuning), st = tr.start;
  const car = { x:st.x - st.tx*45, y:st.y - st.ty*45, ang:Math.atan2(st.ty, st.tx), vx:0, vy:0, angVel:0, vF:0, grass:false, belag:0 };
  P.untergrund(car, tr);
  const rnd = mulberry(seed), p = tr.pts, n = p.length;
  let cp = 0, rundeStart = 0, inp = {};
  const proben = [], runden = [], aufpralle = [], einzel = [];
  for(let s = 0; s < schritte; s++){
    if(art === 'bot'){
      const bi = T.nearest(tr, car.x, car.y).i;
      const z = p[(bi + 14) % n];
      let da = Math.atan2(z.y - car.y, z.x - car.x) - car.ang;
      while(da > Math.PI) da -= 2*Math.PI; while(da < -Math.PI) da += 2*Math.PI;
      const sp = Math.hypot(car.vx, car.vy);
      inp = { up:Math.abs(da) < 0.35 || sp < 150, down:Math.abs(da) > 0.6 && sp > 200, left:da < -0.05, right:da > 0.05, hand:rnd() < 0.02 };
    } else if(art === 'auslauf'){
      inp = P.auslauf(car, tr);
    } else if(s % 12 === 0){
      const b = Math.floor(rnd()*32);
      inp = { up:!!(b&1) || rnd() < 0.5, down:!!(b&2), left:!!(b&4), right:!!(b&8), hand:!!(b&16) && rnd() < 0.3 };
    }
    tr.tick = s;
    const px = car.x, py = car.y;
    const vor = s % 60 === 0 ? zustand(car) : null;
    const a = P.schritt(car, inp, phys, tr, DT);
    if(vor) einzel.push([vor, (inp.up?1:0)|(inp.down?2:0)|(inp.left?4:0)|(inp.right?8:0)|(inp.hand?16:0), s, zustand(car), hx(a)]);
    if(a > 0 && aufpralle.length < 50) aufpralle.push([s, a]);
    if(cp < tr.cps.length){ if(T.crossGate(px, py, car.x, car.y, tr.cps[cp]) >= 0) cp++; }
    else { const f = T.crossGate(px, py, car.x, car.y, tr.start); if(f >= 0){ const z = (s + f)*DT; runden.push(hx(z - rundeStart)); rundeStart = z; cp = 0; } }
    if(s % 60 === 59) proben.push(hxa([s, car.x, car.y, car.ang, car.vx, car.vy, car.angVel, car.vF, car.grass ? 1 : 0, car.belag, car.braking ? 1 : 0]));
  }
  return { datei, auto:autoId, tuning, art, seed, schritte, proben, runden, aufpralle, einzel };
}

// nearest/frameAt sampled
function geoProben(datei, seed){
  const tr = laden(datei), rnd = mulberry(seed), out = [];
  for(let k = 0; k < 200; k++){
    const d = rnd()*tr.total, f = T.frameAt(tr, d), q = rnd()*700 - 350;
    const x = f.x + f.nx*q + (rnd() - 0.5)*80, y = f.y + f.ny*q + (rnd() - 0.5)*80;
    const nr = T.nearest(tr, x, y);
    out.push(hxa([d, f.x, f.y, f.tx, f.ty, x, y, nr.dist, nr.x, nr.y, nr.i]));
  }
  return { datei, total:hx(tr.total), step:hx(tr.step), start:hxo(tr.start), cps:tr.cps.map(hxo), proben:out };
}

// collisions between two cars
function kollisionen(){
  const rnd = mulberry(77), out = [];
  for(let k = 0; k < 300; k++){
    const ia = P.AUTOS[Math.floor(rnd()*4)].id, ib = P.AUTOS[Math.floor(rnd()*4)].id;
    const mk = () => ({ x:rnd()*40, y:rnd()*40, vx:rnd()*400 - 200, vy:rnd()*400 - 200, angVel:rnd()*4 - 2 });
    const ca = mk(), cb = mk(), ein = [ia, ib, hxo(ca), hxo(cb)];
    const j = P.kollision({ car:ca, auto:P.autoVon(ia) }, { car:cb, auto:P.autoVon(ib) });
    out.push([ein, hx(j), hxo(ca), hxo(cb)]);
  }
  return out;
}

const strecken = ['ringstrasse', 'serpentinen', 'waldring', 'kuestenstrasse', 'bergpass', 'monzo', 'monako', 'heckenheim',
                  'hoelljes', 'luedden', 'kunterbunt', 'bonbonbahn', 'vulkaninsel', 'mondscheinpass', 'hafenviertel', 'pool-00', 'pool-17', 'pool-42'];
const faelle = [];
let seed = 1;
for(const s of strecken){
  for(const a of P.AUTOS) faelle.push(fahrt(s, a.id, null, 'bot', seed++, 120*130));
  faelle.push(fahrt(s, 'brocken', [3, 2, 1, 3], 'bot', seed++, 120*130));
  faelle.push(fahrt(s, 'kiesel', [1, 3, 3, 0], 'zufall', seed++, 120*40));
  faelle.push(fahrt(s, 'pfeil', null, 'auslauf', seed++, 120*60));
}
const geo = strecken.map((s, i) => geoProben(s, 500 + i));
fs.mkdirSync(path.join(__dirname, '../godot/testdaten'), { recursive: true });
fs.writeFileSync(path.join(__dirname, '../godot/testdaten/faelle.json'), JSON.stringify({ dt:DT, faelle, geo, kollisionen:kollisionen() }));
console.log(`${faelle.length} Fahrten, ${geo.length} Geometrie-Sätze geschrieben.`);
for(const f of faelle.filter(f => f.art === 'bot' && !f.tuning)) if(!f.runden.length) console.log('keine Runde:', f.datei, f.auto);
