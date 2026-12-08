// Rush – driving physics and cars, shared by the browser (window.Physik) and the game server (Node: require).
// Pure arithmetic without randomness or effects: same inputs -> same path. So the server can
// compute online races and the browser can predict its own car without delay.
// The numbers are taken unchanged from the game ("Blitz" = original physics, do not change without asking).
(function(root, factory){
  if(typeof module === 'object' && module.exports) module.exports = factory(require('./strecken.js'));
  else root.Physik = factory(root.Strecken);
})(this, function(T){
  'use strict';
  const { HALF, SOFT } = T;

  const PHYS_BASIS = {
    asphalt: { max:380, acc:360, brake:720, rev:260, maxRev:140, roll:70,  grip:10, follow:0.9 },
    grass:   { max:190, acc:220, brake:500, rev:200, maxRev:110, roll:160, grip:5,  follow:0.6 },
    // gravel (rally tracks): between asphalt and grass
    schotter:{ max:300, acc:300, brake:560, rev:220, maxRev:120, roll:110, grip:7,   follow:0.8 },
    steer: 3.0,          // max. turn rate (rad/s)
  };
  // top speed must match KR_AUTO_MAX in the server's api/_strecken.php; descriptions in the language file ('auto.<id>')
  const AUTOS = [
    { id:'blitz',   name:'Blitz',   farbe:'#ff3b3b', form:'sport',   L:36, W:20, mods:null },
    { id:'kiesel',  name:'Kiesel',  farbe:'#3b82f6', form:'rallye',  L:34, W:21,
      mods:{ asphalt:{ max:365, acc:345 }, grass:{ max:250, acc:270, grip:7.5, roll:110, follow:0.75 },
             schotter:{ max:325, acc:305, grip:7.5, roll:100, follow:0.82 } } },
    { id:'pfeil',   name:'Pfeil',   farbe:'#facc15', form:'pfeil',   L:40, W:18,
      mods:{ asphalt:{ max:400, grip:8 }, schotter:{ max:262, acc:255, grip:3.5 }, steer:2.6 } },
    { id:'brocken', name:'Brocken', farbe:'#22c55e', form:'brocken', L:38, W:23,
      mods:{ asphalt:{ max:370, acc:330, grip:13 }, grass:{ grip:6 }, schotter:{ acc:240, grip:6.5 }, steer:3.5 } },
  ];
  const autoVon = id => AUTOS.find(a => a.id === id) || AUTOS[0];
  // mass for collisions in online races (rooms "with collisions"): Brocken pushes, Pfeil gets pushed
  const MASSE = { blitz:1, kiesel:1.05, pfeil:0.85, brocken:1.45, polizei:1.3 };   // polizei: police chase

  // Two cars collide (circle approximation): push apart and exchange momentum along the connecting line.
  // a, b: { car, auto }; returns the strength of the impact (0 = no contact). Only the game server computes this.
  function kollision(a, b){
    const ca = a.car, cb = b.car, ra = (a.auto.L + a.auto.W)/4, rb = (b.auto.L + b.auto.W)/4;
    const dx = cb.x - ca.x, dy = cb.y - ca.y, d = Math.hypot(dx, dy), R = ra + rb;
    if(d >= R || d < 1e-6) return 0;
    const nx = dx/d, ny = dy/d, ma = MASSE[a.auto.id] || 1, mb = MASSE[b.auto.id] || 1, ueber = R - d;
    ca.x -= nx*ueber*mb/(ma + mb); ca.y -= ny*ueber*mb/(ma + mb);
    cb.x += nx*ueber*ma/(ma + mb); cb.y += ny*ueber*ma/(ma + mb);
    const vn = (cb.vx - ca.vx)*nx + (cb.vy - ca.vy)*ny;
    if(vn >= 0) return 0;
    const j = -(1 + 0.35)*vn/(1/ma + 1/mb);
    ca.vx -= j/ma*nx; ca.vy -= j/ma*ny;
    cb.vx += j/mb*nx; cb.vy += j/mb*ny;
    // a sideways bump adds some rotation
    const quer = (cb.vx - ca.vx)*-ny + (cb.vy - ca.vy)*nx;
    ca.angVel += Math.max(-2, Math.min(2, quer*0.004/ma)); cb.angVel -= Math.max(-2, Math.min(2, quer*0.004/mb));
    return j;
  }

  // ===== garage: buy and tune cars (prices and limits also in the server's api/_garage.php) =====
  // goal: regular players own everything after 2–3 months (cars 8,000 €, tuning 16 parts x 1,020 €).
  const PREISE = { blitz:0, kiesel:1500, brocken:2500, pfeil:4000 };
  const TEILE = ['motor', 'reifen', 'lenkung', 'gelaende'];
  const STUFEN = [120, 300, 600];            // price of level 1, 2, 3 per part and car
  // effect per level (factor 1 + value*level). Top speed only rises via engine and off-road kit;
  // the server check (api/_strecken.php) uses the same values.
  const TUNING = { motorMax:0.02, motorAcc:0.04, reifenGrip:0.06, reifenGripLose:0.03, lenkung:0.03,
                   gelaendeMax:0.04, gelaendeAcc:0.06, gelaendeGrip:0.06, gelaendeGras:0.05 };
  // tuning: [motor, reifen, lenkung, gelaende] (engine, tyres, steering, off-road) with levels 0..3, or null = stock car
  const tuningOk = tu => Array.isArray(tu) && tu.length === 4 && tu.every(s => Number.isInteger(s) && s >= 0 && s <= STUFEN.length);
  const istGetunt = tu => tuningOk(tu) && tu.some(s => s > 0);

  function physFuer(auto, tuning){
    const m = auto.mods || {};
    const p = {
      asphalt: { ...PHYS_BASIS.asphalt, ...(m.asphalt || {}) },
      grass:   { ...PHYS_BASIS.grass,   ...(m.grass || {}) },
      schotter:{ ...PHYS_BASIS.schotter, ...(m.schotter || {}) },
      steer:   m.steer ?? PHYS_BASIS.steer,
    };
    if(!istGetunt(tuning)) return p;
    const [mo, re, le, ge] = tuning, U = TUNING;
    for(const b of [p.asphalt, p.grass, p.schotter]){ b.max *= 1 + U.motorMax*mo; b.acc *= 1 + U.motorAcc*mo; }
    p.asphalt.grip  *= 1 + U.reifenGrip*re;
    p.schotter.grip *= 1 + U.reifenGripLose*re;
    p.steer *= 1 + U.lenkung*le;
    p.schotter.max  *= 1 + U.gelaendeMax*ge; p.schotter.acc *= 1 + U.gelaendeAcc*ge; p.schotter.grip *= 1 + U.gelaendeGrip*ge;
    p.grass.max *= 1 + U.gelaendeGras*ge; p.grass.acc *= 1 + U.gelaendeGras*ge;
    return p;
  }

  // One physics step. car: { x, y, ang, vx, vy, angVel, grass, belag } is modified (plus vF, braking).
  // inp: { up, down, left, right, hand }. Returns: impact speed at the barrier (0 = no impact).
  // ===== objects on fun tracks (track.objekte, from the track JSON) =====
  // The effect depends only on the car's position (no own state): same inputs -> same path,
  // so game server, browser prediction and time check stay in agreement.
  //   oel     – almost no grip, the car slides           matsch – drives like grass (slow)
  //   boost   – speed boost up to 135 % of top speed    banane – short spin, a bit slower (only above 80 px/s)
  //   pilz    – springy mushroom, the car bounces off   schanze – jump: no throttle or steering in the flight zone (only with speed > 150 px/s)
  const BOOST = 1.35;
  function objektWirkung(car, track){
    const w = { oel:false, matsch:false, boost:false, flug:0, banane:0, pilz:null };
    for(const o of track.objekte){
      // placed objects (online items) only act within their tick span [ab, bis); the caller sets track.tick
      if(o.ab !== undefined && (track.tick < o.ab || track.tick >= o.bis)) continue;
      const dx = car.x - o.x, dy = car.y - o.y;
      if(o.a === 'schanze'){
        const lng = dx*Math.cos(o.ang) + dy*Math.sin(o.ang), quer = -dx*Math.sin(o.ang) + dy*Math.cos(o.ang);
        // only fly with momentum towards the ramp – otherwise a slow car would stand in the flight zone without throttle or steering
        const schwung = car.vx*Math.cos(o.ang) + car.vy*Math.sin(o.ang);
        if(lng > 0 && lng < o.l && Math.abs(quer) < o.r && schwung > 150) w.flug = Math.sin(Math.PI*lng/o.l);
        continue;
      }
      if(dx*dx + dy*dy > o.r*o.r) continue;
      if(o.a === 'oel') w.oel = true;
      else if(o.a === 'matsch') w.matsch = true;
      else if(o.a === 'boost') w.boost = true;
      else if(o.a === 'banane') w.banane = dx*Math.sin(car.ang) - dy*Math.cos(car.ang) >= 0 ? 1 : -1;
      else if(o.a === 'pilz' || o.a === 'huetchen') w.pilz = o;     // cone (online item) bounces like a mushroom
    }
    return w;
  }
  // jump height 0..1 at a position (for display: car larger, shadow offset)
  function flughoehe(track, x, y){
    if(!track || !track.objekte) return 0;
    let h = 0;
    for(const o of track.objekte){
      if(o.a !== 'schanze') continue;
      const dx = x - o.x, dy = y - o.y, lng = dx*Math.cos(o.ang) + dy*Math.sin(o.ang), quer = -dx*Math.sin(o.ang) + dy*Math.cos(o.ang);
      if(lng > 0 && lng < o.l && Math.abs(quer) < o.r) h = Math.max(h, Math.sin(Math.PI*lng/o.l));
    }
    return h;
  }

  // turbo (online item): one-off boost to 135 % of top speed, then the car slows down as after a boost pad
  function turbo(car, phys){
    const fx = Math.cos(car.ang), fy = Math.sin(car.ang), vF = car.vx*fx + car.vy*fy, ziel = phys.asphalt.max*BOOST;
    if(vF < ziel){ car.vx += (ziel - vF)*fx; car.vy += (ziel - vF)*fy; }
  }

  function schritt(car, inp, phys, track, dt){
    const w = track.objekte ? objektWirkung(car, track) : null;
    let P = car.grass ? phys.grass : (car.belag === 1 ? phys.schotter : phys.asphalt);
    if(w){
      if(w.matsch) P = phys.grass;
      if(w.flug) inp = { hand:false };        // in the air: no throttle, no brake, no steering
    }
    const oldAng = car.ang;
    const fx=Math.cos(oldAng), fy=Math.sin(oldAng), rx=-fy, ry=fx;
    let vF = car.vx*fx + car.vy*fy;
    let vS = car.vx*rx + car.vy*ry;

    // throttle / brake / reverse
    if(inp.up){
      if(vF < -5) vF += P.brake*dt;
      else vF += P.acc*dt*Math.max(0, 1 - vF/P.max);
    }
    if(inp.down){
      if(vF > 5) vF -= P.brake*dt;
      else vF -= P.rev*dt*Math.max(0, 1 + vF/P.maxRev);
    }
    if(!inp.up && !inp.down){
      const roll = P.roll*dt;
      vF = Math.abs(vF) <= roll ? 0 : vF - Math.sign(vF)*roll;
    }
    if(vF > P.max) vF -= (vF - P.max)*3*dt;   // from asphalt onto grass: slow down gently
    if(inp.hand) vF -= vF*0.8*dt;
    if(w){
      if(w.boost) vF = Math.max(vF, P.max*BOOST);
      if(w.banane && Math.abs(vF) > 80) vF -= vF*3*dt;   // only cars with speed slide (otherwise endless spinning while standing)
    }

    // steering: turn rate grows with speed, slightly limited at high speed
    const sp = Math.abs(vF);
    const steerIn = (inp.right?1:0) - (inp.left?1:0);
    const k = Math.min(1, sp/60) * (1 - 0.3*Math.min(1, sp/400));
    const target = steerIn * phys.steer * k * (vF < 0 ? -1 : 1) * (inp.hand ? 1.25 : 1);
    car.angVel += (target - car.angVel) * Math.min(1, 16*dt);
    if(w && w.banane && sp > 80) car.angVel = 11*w.banane;
    car.ang += car.angVel*dt;

    // velocity turns (mostly) with the car -> direct arcade feel.
    // with the handbrake it mostly stays -> drift.
    let follow = inp.hand ? 0.15 : P.follow, grip = inp.hand ? 1.6 : P.grip;
    if(w && w.oel){ follow = 0.1; grip = 0.4; }
    if(w && w.flug){ follow = 0; grip = 0; }
    const a2 = oldAng + (car.ang - oldAng)*follow;
    const gx=Math.cos(a2), gy=Math.sin(a2);
    vS *= Math.exp(-grip*dt);
    car.vx = gx*vF - gy*vS;
    car.vy = gy*vF + gx*vS;

    car.x += car.vx*dt;
    car.y += car.vy*dt;
    car.vF = vF;
    car.braking = (inp.down && vF > 5) || inp.hand;

    // surface + barrier
    let aufprall = 0;
    if(w && w.pilz){                          // mushroom: push out and bounce back hard
      const o = w.pilz, dx = car.x - o.x, dy = car.y - o.y, d = Math.hypot(dx, dy) || 1, nx = dx/d, ny = dy/d;
      car.x = o.x + nx*(o.r + 0.5); car.y = o.y + ny*(o.r + 0.5);
      const vn = car.vx*nx + car.vy*ny;
      if(vn < 0){ car.vx -= 1.9*vn*nx; car.vy -= 1.9*vn*ny; aufprall = -vn; }
    }
    const bande = track.soft || SOFT, halb = track.half || HALF;   // width per track (otherwise as always)
    let nr = T.nearest(track, car.x, car.y);
    if(nr.dist > bande){
      const nx=(car.x-nr.x)/nr.dist, ny=(car.y-nr.y)/nr.dist;
      car.x = nr.x + nx*(bande-0.5); car.y = nr.y + ny*(bande-0.5);
      const vn = car.vx*nx + car.vy*ny;
      if(vn > 0){
        car.vx -= 1.4*vn*nx; car.vy -= 1.4*vn*ny;
        car.vx *= 0.8; car.vy *= 0.8;
        aufprall = vn;
      }
      nr = T.nearest(track, car.x, car.y);
    }
    car.grass = nr.dist > halb + 6;
    car.belag = T.belagAn(track, nr.i);
    return aufprall;
  }

  // determine the surface at the current position (when placing a car)
  function untergrund(car, track){
    const nr = T.nearest(track, car.x, car.y);
    car.grass = nr.dist > (track.half || HALF) + 6;
    car.belag = T.belagAn(track, nr.i);
  }

  // After the finish (online): the car keeps driving slowly along the track instead of rolling out and stopping
  // at the barrier. The keys depend only on the car and the track -> server and browser compute exactly the same.
  const AUSLAUF_TEMPO = 170, AUSLAUF_VORAUS = 150;
  function auslauf(car, track){
    const nr = T.nearest(track, car.x, car.y), z = T.frameAt(track, (nr.i + 0.5)*track.step + AUSLAUF_VORAUS);
    let da = Math.atan2(z.y - car.y, z.x - car.x) - car.ang;
    while(da > Math.PI) da -= 2*Math.PI; while(da < -Math.PI) da += 2*Math.PI;
    const vF = car.vx*Math.cos(car.ang) + car.vy*Math.sin(car.ang);
    if(Math.abs(da) > 2 && vF < 60)          // facing the wrong way and slow (e.g. after a spin): reset and turn around
      return { down:true, left:da > 0, right:da < 0 };
    return { up:vF < AUSLAUF_TEMPO, down:vF > 220 && Math.abs(da) > 0.5, left:da < -0.05, right:da > 0.05 };
  }

  return { PHYS_BASIS, AUTOS, autoVon, physFuer, schritt, untergrund, auslauf, flughoehe, turbo, kollision, MASSE, BOOST, PREISE, TEILE, STUFEN, TUNING, tuningOk, istGetunt };
});
