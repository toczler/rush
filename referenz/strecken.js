// Rush – track geometry.
// Used in the browser (window.Strecken) and by the track build tool (Node).
// The tracks with leaderboards are pre-built as JSON, so browser and server
// are guaranteed to use the same geometry. Only "Freies Fahren" (free driving) builds tracks live.
(function(root, factory){
  if(typeof module === 'object' && module.exports) module.exports = factory();
  else root.Strecken = factory();
})(this, function(){
  'use strict';

  const HALF   = 60;     // half asphalt width
  const SOFT   = 230;    // distance centre line -> barrier (asphalt + grass strip)
  const STEP   = 10;     // distance between track points (px)
  const SMOOTH = 120;    // smoothing passes of the centre line
  const SCALE  = 1.3;    // track size (larger = longer lap)

  // ===== random numbers (seeded, so tracks are reproducible) =====
  function mulberry32(seed){
    return function(){
      let t = seed += 0x6D2B79F5;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  // ===== fixed tracks (id = leaderboard key) =====
  // land = landscape beside the track (looks only): wald | wueste | schnee | kueste | stadt
  const FEST = [
    { id:'ringstrasse', name:'Ringstraße', land:'wald', empfohlen:'pfeil', ctrl:[
      [300,300],[900,180],[1500,300],[1950,200],[2350,420],[2380,850],[2050,1050],[1650,950],
      [1350,1120],[1450,1400],[1150,1580],[650,1480],[300,1200],[420,850],[220,580] ] },
    { id:'serpentinen', name:'Serpentinen', land:'wueste', empfohlen:'pfeil', ctrl:[
      [300,420],[800,260],[1250,470],[1650,260],[2150,380],[2350,780],[2050,1100],[2250,1450],
      [1850,1680],[1420,1460],[1000,1680],[580,1520],[300,1220],[520,900],[260,680] ] },
    { id:'waldring',       name:'Waldring', land:'wald',       seed:2026, empfohlen:'pfeil' },
    { id:'kuestenstrasse', name:'Küstenstraße', land:'kueste',   seed:53, empfohlen:'pfeil' },
    { id:'bergpass',       name:'Bergpass', land:'schnee',       seed:1848, empfohlen:'pfeil' },
    // tracks after real circuits (shape only, names altered); empfohlen = the car that is fastest there according to the bot
    // after Monza: start/finish, first chicane, Curva Grande, second chicane, Lesmos, Ascari, Parabolica
    { id:'monzo', name:'Monzo', land:'wald', empfohlen:'pfeil', glatt:40, ctrl:[
      [700,1500],[1400,1500],[2000,1500],[2100,1430],[2200,1500],[2450,1400],[2620,1100],[2640,820],
      [2560,700],[2640,600],[2580,420],[2400,300],[2220,340],[1700,480],[1200,600],[1020,580],[930,700],[780,690],
      [600,860],[400,1050],[200,1200],[180,1420],[400,1500] ] },
    // after Monaco: Ste Devote, Beau Rivage, Casino, Mirabeau, hairpin, Portier, tunnel, chicane, Tabac, Piscine, Rascasse
    { id:'monako', name:'Monako', land:'stadt', empfohlen:'brocken', glatt:20, ctrl:[
      [600,1400],[1200,1400],[1380,1330],[1430,1150],[1600,800],[1720,600],[1900,560],[2050,660],[2150,850],[2050,960],
      [1880,1020],[1880,1180],[2100,1230],[2350,1230],[2480,1120],[2620,1300],[2550,1600],[2300,1780],[2050,1820],
      [1900,1740],[1780,1850],[1500,1860],[1350,1760],[1180,1860],[980,1760],[750,1830],[520,1720],[440,1520] ] },
    // after Hockenheim: north curve, Parabolika, hairpin, stadium section, Motodrom (Sachs, south curve)
    { id:'heckenheim', name:'Heckenheim', land:'wald', empfohlen:'brocken', glatt:40, ctrl:[
      [600,1400],[480,1050],[620,780],[1100,620],[1700,400],[2250,250],[2550,320],[2520,560],[2250,620],
      [1750,780],[1400,900],[1250,1050],[1400,1200],[1250,1350],[1000,1450],[1050,1650],[800,1720],[620,1620] ] },
    // after the Höljes rallycross track: lots of gravel
    { id:'hoelljes', name:'Hölljes', land:'schnee', empfohlen:'kiesel', glatt:50, abschnitte:[[0.15,0.75,'schotter']], ctrl:[
      [400,1200],[400,700],[700,400],[1200,450],[1500,750],[1900,500],[2300,600],[2300,1000],[1900,1150],[1600,1450],[1100,1500],[700,1500] ] },
    // after the Lydden Hill rallycross track: two gravel parts, otherwise flowing asphalt (all-rounder track)
    { id:'luedden', name:'Lüdden Hill', land:'wald', empfohlen:'blitz', abschnitte:[[0.1,0.2,'schotter'],[0.55,0.75,'schotter']], ctrl:[
      [500,1300],[350,950],[600,600],[1100,450],[1600,300],[2100,450],[2250,850],[1900,1050],[1550,1000],[1300,1250],[1600,1450],[1200,1650],[800,1600] ] },
    // fun track with obstacles. objekte: [type, fraction of the lap, sideways in half lane widths]
    // new tracks can unlock later for everyone with frei_ab:'YYYY-MM-DD', preis:800 (buy before then).
    { id:'kunterbunt', name:'Kunterbunt', land:'bunt', empfohlen:'brocken', glatt:50, ctrl:[
      [400,1300],[400,800],[650,500],[1050,450],[1300,700],[1550,450],[1950,400],[2300,600],[2350,1000],
      [2100,1250],[1750,1150],[1500,1400],[1100,1550],[700,1550] ],
      objekte:[ ['boost',0.05,0], ['banane',0.12,0.5], ['banane',0.13,-0.4], ['schanze',0.18,0], ['oel',0.26,0.3],
                ['pilz',0.32,0.75], ['pilz',0.34,-0.75], ['boost',0.40,-0.3], ['matsch',0.47,0.55], ['oel',0.53,-0.35],
                ['schanze',0.60,0], ['banane',0.66,0], ['boost',0.72,0.3], ['pilz',0.78,0], ['oel',0.84,0.4],
                ['matsch',0.90,-0.5], ['boost',0.95,0] ] },
    // wide fun tracks (breite 1.8) for online races with collisions and items; free from 16.10., buy before then
    { id:'bonbonbahn', name:'Bonbonbahn', land:'bonbon', empfohlen:'pfeil', breite:1.8, glatt:50, frei_ab:'2026-10-16', preis:600, ctrl:[
      [400,1500],[400,900],[700,500],[1300,400],[1800,600],[2000,1000],[2400,700],[2900,800],[3000,1300],
      [2700,1700],[2100,1750],[1700,1500],[1300,1800],[800,1850] ],
      objekte:[ ['boost',0.04,-0.4], ['boost',0.04,0.4], ['banane',0.10,0.6], ['banane',0.11,-0.2], ['schanze',0.16,0],
                ['pilz',0.24,-0.5], ['pilz',0.26,0.5], ['oel',0.31,0], ['boost',0.37,0.5], ['matsch',0.42,-0.55],
                ['banane',0.48,0.3], ['banane',0.49,-0.6], ['schanze',0.55,0], ['oel',0.63,0.5], ['oel',0.64,-0.5],
                ['pilz',0.70,0], ['boost',0.76,-0.5], ['matsch',0.82,0.5], ['banane',0.88,0], ['boost',0.94,0.4] ] },
    { id:'vulkaninsel', name:'Vulkaninsel', land:'vulkan', empfohlen:'pfeil', breite:1.8, glatt:50, frei_ab:'2026-10-16', preis:600, ctrl:[
      [500,1200],[600,600],[1200,300],[1900,350],[2500,600],[2800,1100],[2600,1600],[2000,1800],[1500,1500],[1100,1750],[700,1650] ],
      objekte:[ ['boost',0.05,0], ['oel',0.11,-0.5], ['oel',0.12,0.4], ['schanze',0.19,0], ['banane',0.26,0.5],
                ['banane',0.27,-0.5], ['pilz',0.33,0], ['boost',0.39,-0.4], ['matsch',0.45,0.5], ['schanze',0.52,0],
                ['oel',0.60,0], ['pilz',0.66,-0.6], ['pilz',0.67,0.6], ['boost',0.73,0.3], ['banane',0.80,-0.3],
                ['oel',0.86,0.55], ['matsch',0.91,-0.5], ['boost',0.96,0] ] },
    // night track: nacht = dark, only headlights, lamps and cat's eyes light up (looks only)
    { id:'mondscheinpass', name:'Mondscheinpass', land:'wald', nacht:true, empfohlen:'pfeil', glatt:80, ctrl:[
      [400,1200],[300,800],[600,500],[1000,600],[1200,300],[1700,250],[2000,550],[1750,850],[2100,1100],[2600,1000],
      [2800,1400],[2400,1750],[1800,1650],[1400,1850],[900,1700],[700,1400] ] },
    // city course with angular blocks (breite 1.5); jagd = this track has the "police chase" mode (single player)
    { id:'hafenviertel', name:'Hafenviertel', land:'stadt', breite:1.5, glatt:20, jagd:true, ctrl:[
      [850,400],[1300,400],[1300,850],[2100,850],[2100,400],[3000,400],[3000,1200],[2500,1200],[2500,1800],[1400,1800],[1400,1300],[400,1300],[400,400] ] },
  ];
  const POOL_SEED = 10001;   // daily tracks: seeds POOL_SEED .. POOL_SEED+POOL-1
  const POOL      = 60;
  const LAENDER   = ['wald', 'wueste', 'schnee', 'kueste', 'stadt'];   // (bunt, bonbon, vulkan only for fun tracks)   // landscape of the daily tracks: in turn

  // ===== geometry =====
  function catmull(p0,p1,p2,p3,t){
    const t2=t*t, t3=t2*t;
    return {
      x: 0.5*((2*p1.x)+(-p0.x+p2.x)*t+(2*p0.x-5*p1.x+4*p2.x-p3.x)*t2+(-p0.x+3*p1.x-3*p2.x+p3.x)*t3),
      y: 0.5*((2*p1.y)+(-p0.y+p2.y)*t+(2*p0.y-5*p1.y+4*p2.y-p3.y)*t2+(-p0.y+3*p1.y-3*p2.y+p3.y)*t3),
    };
  }

  // control points -> closed, evenly sampled centre line
  function buildTrack(ctrl, glatt = SMOOTH){
    ctrl = ctrl.map(p => ({ x:p.x*SCALE, y:p.y*SCALE }));
    const n = ctrl.length, dense = [];
    for(let i=0;i<n;i++){
      const p0=ctrl[(i-1+n)%n], p1=ctrl[i], p2=ctrl[(i+1)%n], p3=ctrl[(i+2)%n];
      for(let s=0;s<40;s++) dense.push(catmull(p0,p1,p2,p3,s/40));
    }
    let tr = resample(dense);
    // smoothing: widens tight corners (no "angular" hairpins)
    for(let it=0; it<glatt; it++){
      const p = tr.pts, m = p.length;
      tr.pts = p.map((q,i) => {
        const a = p[(i-1+m)%m], b = p[(i+1)%m];
        return { x:q.x*0.5 + (a.x+b.x)*0.25, y:q.y*0.5 + (a.y+b.y)*0.25 };
      });
    }
    return resample(tr.pts);
  }

  // closed polygon -> points at a fixed distance STEP
  function resample(dense){
    const acc = [0];
    for(let i=1;i<=dense.length;i++){
      const a=dense[i-1], b=dense[i % dense.length];
      acc.push(acc[i-1] + Math.hypot(b.x-a.x, b.y-a.y));
    }
    const total = acc[dense.length];
    const cnt = Math.round(total / STEP), step = total / cnt;
    const pts = [];
    let j = 0;
    for(let k=0;k<cnt;k++){
      const d = k*step;
      while(acc[j+1] < d) j++;
      const t = (d-acc[j]) / Math.max(1e-9, acc[j+1]-acc[j]);
      const a = dense[j], b = dense[(j+1) % dense.length];
      pts.push({ x:a.x+(b.x-a.x)*t, y:a.y+(b.y-a.y)*t });
    }
    return { pts, step, total };
  }

  // random star-shaped track: angles increase monotonically -> it never crosses itself
  function randomCtrl(rnd){
    const n = 9 + Math.floor(rnd()*5);
    const R = 900 + rnd()*200;
    const pts = [];
    let prev = 0.75;
    for(let i=0;i<n;i++){
      const a = (i/n)*Math.PI*2 + (rnd()-0.5)*(Math.PI*2/n)*0.6;
      const r = prev*0.35 + (0.45 + rnd()*0.55)*0.65;   // radius smoothed, otherwise jagged
      prev = r;
      pts.push({ x:Math.cos(a)*R*r*1.3, y:Math.sin(a)*R*r*0.9 });
    }
    return pts;
  }

  // ===== width per track =====
  // breite = factor for the lane (e.g. 1.8 for fun tracks with collisions); the run-off to the barrier keeps
  // its width. Without a value (all older tracks) HALF/SOFT apply unchanged.
  const halbVon  = tr => tr.half || HALF;
  const bandeVon = tr => tr.soft || SOFT;
  function breiteSetzen(tr, breite){
    if(breite && breite !== 1){ tr.half = Math.round(HALF*breite); tr.soft = tr.half + (SOFT - HALF); tr.breite = breite; }
    return tr;
  }

  // checks the minimum distance between track parts and the minimum corner radius
  // (fixed tracks after real circuits may have tighter hairpins: smaller minRadius)
  function validTrack(tr, minRadius = 110){
    const p = tr.pts, n = p.length;
    const minGap2 = (2*halbVon(tr) + 160) ** 2;
    const minArc = Math.ceil(900 / tr.step);
    for(let i=0;i<n;i+=2){
      for(let j=i+minArc;j<n;j+=2){
        if(n-(j-i) < minArc) continue;
        const dx=p[i].x-p[j].x, dy=p[i].y-p[j].y;
        if(dx*dx+dy*dy < minGap2) return false;
      }
    }
    for(let i=0;i<n;i++){
      const a=p[(i-3+n)%n], b=p[i], c=p[(i+3)%n];
      const a1=Math.atan2(b.y-a.y,b.x-a.x), a2=Math.atan2(c.y-b.y,c.x-b.x);
      let da = Math.abs(a2-a1); if(da>Math.PI) da = 2*Math.PI-da;
      if(da > 1e-6 && (3*tr.step)/da < minRadius) return false;
    }
    return true;
  }

  function genTrack(seed){
    const rnd = mulberry32(seed);
    let tr = null;
    for(let attempt=0; attempt<60; attempt++){
      tr = buildTrack(randomCtrl(rnd));
      if(validTrack(tr)) break;
    }
    return tr;
  }

  // build the track of a definition (fixed or by seed)
  function buildDef(def){
    const tr = def.seed != null ? genTrack(def.seed) : buildTrack(def.ctrl.map(([x,y]) => ({x,y})), def.glatt);
    return objekteSetzen(belagSetzen(breiteSetzen(tr, def.breite), def), def);
  }

  // starting grid for online races: two cars side by side per row, rows offset by 60 px (browser and game server)
  // slots follow the centre line backwards (even if there is a corner behind the start), rows 70 px apart,
  // further apart on wide tracks. seite/nx/ny: for the name next to the car.
  function startPlatz(tr, i){
    const zurueck = 45 + Math.floor(i/2)*70, seite = i % 2 ? -1 : 1, quer = seite*Math.max(26, Math.round(halbVon(tr)*0.4));
    const f = frameAt(tr, -zurueck);
    return { x:f.x + f.nx*quer, y:f.y + f.ny*quer, ang:Math.atan2(f.ty, f.tx), seite, nx:f.nx, ny:f.ny };
  }

  // ❓ boxes for online races with items: 3 rows of 3 boxes (same position in browser and game server)
  function extraKisten(tr){
    const kisten = [];
    for(const anteil of [0.17, 0.47, 0.77]) for(const quer of [-0.55, 0, 0.55]){
      const f = frameAt(tr, anteil*tr.total);
      kisten.push({ x:Math.round((f.x + f.nx*quer*halbVon(tr))*10)/10, y:Math.round((f.y + f.ny*quer*halbVon(tr))*10)/10 });
    }
    return kisten;
  }

  // obstacles (fun tracks): compute position and direction from [type, fraction, sideways]. The effect is in
  // physik.js (objektWirkung); radius r, for the ramp r = half width of the flight zone and l = jump length.
  const OBJ_R = { oel:34, matsch:52, boost:30, banane:14, pilz:22 };
  function objekteSetzen(tr, def){
    if(!def.objekte) return tr;
    const rund = (v, n) => Math.round(v*n)/n;
    tr.objekte = def.objekte.map(([a, anteil, quer = 0]) => {
      const f = frameAt(tr, anteil*tr.total);
      const o = { a, x:rund(f.x + f.nx*quer*halbVon(tr), 10), y:rund(f.y + f.ny*quer*halbVon(tr), 10), ang:rund(Math.atan2(f.ty, f.tx), 1000), r:OBJ_R[a] };
      if(a === 'schanze'){ o.r = bandeVon(tr); o.l = 190; if(tr.half) o.b = tr.half + 14; }   // b: half ramp width (drawing)
      return o;
    });
    return tr;
  }

  // JSON form (flat array) -> track
  function fromFlat(flat){
    const pts = [];
    for(let i=0;i<flat.length;i+=2) pts.push({ x:flat[i], y:flat[i+1] });
    let total = 0;
    for(let i=0;i<pts.length;i++){
      const a=pts[i], b=pts[(i+1)%pts.length];
      total += Math.hypot(b.x-a.x, b.y-a.y);
    }
    return { pts, step: total/pts.length, total };
  }
  function toFlat(tr){
    const out = [];
    for(const p of tr.pts) out.push(Math.round(p.x*10)/10, Math.round(p.y*10)/10);
    return out;
  }

  // point, tangent and normal at arc length d
  function frameAt(tr, d){
    const n = tr.pts.length;
    d = ((d % tr.total) + tr.total) % tr.total;
    const f = d / tr.step, i = Math.floor(f) % n, t = f - Math.floor(f);
    const a = tr.pts[i], b = tr.pts[(i+1)%n];
    let tx=b.x-a.x, ty=b.y-a.y; const l=Math.hypot(tx,ty)||1; tx/=l; ty/=l;
    return { x:a.x+(b.x-a.x)*t, y:a.y+(b.y-a.y)*t, tx, ty, nx:-ty, ny:tx };
  }

  // gate across the track – reaches over asphalt AND grass up to the barrier
  function makeGate(tr, d){
    const f = frameAt(tr, d);
    const so = bandeVon(tr);
    return { ...f, ax:f.x+f.nx*so, ay:f.y+f.ny*so, bx:f.x-f.nx*so, by:f.y-f.ny*so };
  }

  // start at d=0, checkpoints evenly spaced (number depends on length).
  // the same rule is in the server's api/_basis.php (server check).
  function cpCount(total){ return Math.max(4, Math.min(8, Math.round(total / 1300))); }
  function addGates(tr){
    const n = cpCount(tr.total);
    tr.start = makeGate(tr, 0);
    tr.cps = [];
    for(let i=1;i<=n;i++) tr.cps.push(makeGate(tr, tr.total * i / (n+1)));
    return tr;
  }

  // nearest point on the centre line
  // grid for fast lookup: every centre-line piece is listed in all cells (96 px) it touches.
  // nearest() only checks the pieces in the cells around the point (±300 px) with the same calculation as the full
  // search; on equal distance the piece with the lower number wins, as there -> exactly the same result.
  // if the best piece is further than 300 px away (e.g. houses far beside the track), the whole track is searched.
  const RASTER = 96, SUCHE = 300, rasterCache = new WeakMap();
  function rasterVon(p){
    let r = rasterCache.get(p);
    if(r) return r;
    const n = p.length;
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for(const q of p){ if(q.x < minX) minX = q.x; if(q.y < minY) minY = q.y; if(q.x > maxX) maxX = q.x; if(q.y > maxY) maxY = q.y; }
    const ox = Math.floor(minX/RASTER), oy = Math.floor(minY/RASTER);
    const bw = Math.floor(maxX/RASTER) - ox + 1, bh = Math.floor(maxY/RASTER) - oy + 1;
    const zellen = Array.from({ length:bw*bh }, () => []);
    for(let i=0;i<n;i++){
      const a=p[i], b=p[(i+1)%n];
      const x0=Math.floor(Math.min(a.x,b.x)/RASTER)-ox, x1=Math.floor(Math.max(a.x,b.x)/RASTER)-ox;
      const y0=Math.floor(Math.min(a.y,b.y)/RASTER)-oy, y1=Math.floor(Math.max(a.y,b.y)/RASTER)-oy;
      for(let cx=x0;cx<=x1;cx++) for(let cy=y0;cy<=y1;cy++) zellen[cy*bw + cx].push(i);
    }
    r = { zellen, ox, oy, bw, bh, stempel:new Uint32Array(n), runde:0 };
    rasterCache.set(p, r);
    return r;
  }
  function nearest(tr, x, y){
    const p = tr.pts, n = p.length, r = rasterVon(p);
    let bd = Infinity, bi = 0, bt = 0;
    if(++r.runde >= 0xffffffff){ r.stempel.fill(0); r.runde = 1; }
    const cx0=Math.max(0, Math.floor((x-SUCHE)/RASTER)-r.ox), cx1=Math.min(r.bw-1, Math.floor((x+SUCHE)/RASTER)-r.ox);
    const cy0=Math.max(0, Math.floor((y-SUCHE)/RASTER)-r.oy), cy1=Math.min(r.bh-1, Math.floor((y+SUCHE)/RASTER)-r.oy);
    for(let cy=cy0;cy<=cy1;cy++) for(let cx=cx0;cx<=cx1;cx++){
      const l = r.zellen[cy*r.bw + cx];
      for(let k=0;k<l.length;k++){
        const i = l[k];
        if(r.stempel[i] === r.runde) continue;
        r.stempel[i] = r.runde;
        const a=p[i], b=p[(i+1)%n];
        const abx=b.x-a.x, aby=b.y-a.y;
        let t = ((x-a.x)*abx + (y-a.y)*aby) / (abx*abx + aby*aby);
        t = t<0 ? 0 : t>1 ? 1 : t;
        const dx=a.x+abx*t-x, dy=a.y+aby*t-y, d=dx*dx+dy*dy;
        if(d<bd || (d===bd && i<bi)){ bd=d; bi=i; bt=t; }
      }
    }
    if(bd > SUCHE*SUCHE){   // nothing nearby: full search as before
      bd = Infinity; bi = 0; bt = 0;
      for(let i=0;i<n;i++){
        const a=p[i], b=p[(i+1)%n];
        const abx=b.x-a.x, aby=b.y-a.y;
        let t = ((x-a.x)*abx + (y-a.y)*aby) / (abx*abx + aby*aby);
        t = t<0 ? 0 : t>1 ? 1 : t;
        const dx=a.x+abx*t-x, dy=a.y+aby*t-y, d=dx*dx+dy*dy;
        if(d<bd){ bd=d; bi=i; bt=t; }
      }
    }
    const a=p[bi], b=p[(bi+1)%n];
    return { dist:Math.sqrt(bd), x:a.x+(b.x-a.x)*bt, y:a.y+(b.y-a.y)*bt, i:bi };
  }

  // ===== road surface =====
  // 0 = asphalt, 1 = gravel. One value per track point (tr.belag); without a value asphalt everywhere.
  // in the definition: belag:'schotter' (whole track) or abschnitte:[[from, to, 'schotter'], ...] as a fraction of the length (0..1).
  const BELAG = { asphalt:0, schotter:1 };
  const belagAn = (tr, i) => tr.belag ? tr.belag[i] : 0;
  function belagSetzen(tr, def){
    if(!def.belag && !def.abschnitte) return tr;
    const n = tr.pts.length, b = new Uint8Array(n).fill(BELAG[def.belag || 'asphalt']);
    for(const [von, bis, art] of def.abschnitte || []){
      for(let i = Math.floor(von*n); i < Math.min(n, Math.ceil(bis*n)); i++) b[i] = BELAG[art];
    }
    tr.belag = b;
    return tr;
  }
  // for JSON: runs [[from, to (excl.), code], ...] only for non-asphalt
  function belagLaeufe(tr){
    const out = [];
    if(!tr.belag) return out;
    for(let i = 0; i < tr.belag.length; ){
      let j = i; while(j < tr.belag.length && tr.belag[j] === tr.belag[i]) j++;
      if(tr.belag[i]) out.push([i, j, tr.belag[i]]);
      i = j;
    }
    return out;
  }
  function belagAusLaeufen(tr, laeufe){
    if(!laeufe || !laeufe.length) return tr;
    tr.belag = new Uint8Array(tr.pts.length);
    for(const [a, b, c] of laeufe) tr.belag.fill(c, a, b);
    return tr;
  }

  // Does the movement p0->p1 cross the gate (in driving direction)? Returns fraction t or -1
  function crossGate(p0x,p0y,p1x,p1y,g){
    const rx=p1x-p0x, ry=p1y-p0y;
    if(rx*g.tx + ry*g.ty <= 0) return -1;
    const sx=g.bx-g.ax, sy=g.by-g.ay;
    const den = rx*sy - ry*sx;
    if(Math.abs(den) < 1e-9) return -1;
    const qx=g.ax-p0x, qy=g.ay-p0y;
    const t=(qx*sy-qy*sx)/den, u=(qx*ry-qy*rx)/den;
    return (t>=0 && t<=1 && u>=0 && u<=1) ? t : -1;
  }

  // daily track: date (UTC) -> index in the pool. Same formula in the server's api/_basis.php.
  function tagIndex(datum){
    const [y,m,d] = datum.split('-').map(Number);
    return Math.floor(Date.UTC(y, m-1, d) / 86400000) % POOL;
  }
  function heuteUTC(){ return new Date().toISOString().slice(0,10); }

  return {
    HALF, SOFT, STEP, FEST, POOL, POOL_SEED, LAENDER, extraKisten, startPlatz, halbVon, bandeVon, breiteSetzen, BELAG, belagAn, belagSetzen, belagLaeufe, belagAusLaeufen,
    mulberry32, buildTrack, genTrack, buildDef, validTrack, fromFlat, toFlat,
    frameAt, makeGate, addGates, cpCount, nearest, crossGate, tagIndex, heuteUTC,
  };
});
