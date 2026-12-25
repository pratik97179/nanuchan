/* A child that lives: it blends between poses, follows on springs, walks where it wants to go and looks at what matters. */
const ART = {}, use = (name, x = 0, y = 0, s = 1, a = 0, o = '') => `<use href="#${name}" transform="translate(${r2(x)} ${r2(y)})${a ? ` rotate(${r2(a)})` : ''}${s === 1 ? '' : ` scale(${r2(s)})`}" ${o}/>`;
const fade = (o, a) => o < .02 ? '' : o > .98 ? a : `<g opacity="${r2(o)}">${a}</g>`;

/* How each animal moves. slow stretches every movement, hop is how high joy goes. */
const TEMPER = {
  cat: { slow: 1, speed: 250, hop: 1, soft: 1, wag: t => Math.sin(t * 2.3) * 8, gait: { step: 74, reach: 20, lift: 13, bounce: 5, sway: 3, hip: 2, arm: 13, stance: .5 } },
  penguin: { slow: 1.12, speed: 165, hop: .7, soft: .8, wag: t => Math.sin(t * 3) * 5, gait: { step: 40, reach: 9, lift: 9, bounce: 2, sway: 10, hip: 4, arm: 5, stance: .5 } },
  panda: { slow: 1.45, speed: 150, hop: .6, soft: .8, wag: t => Math.sin(t * 1.4) * 4, gait: { step: 60, reach: 13, lift: 8, sway: 5, bounce: 2, hip: 2, arm: 8, stance: .5 } },
  dog: { slow: .8, speed: 350, hop: 1.6, soft: 1.2, wag: t => Math.sin(t * 15) * 16, gait: { step: 96, reach: 27, lift: 21, bounce: 13, sway: 4, hip: 2, arm: 14, stance: .4 } } };
/* What age does to it. A baby scoots along on its bottom, a toddler wobbles. */
const YEARS = {
  baby: { rig: { age: 'baby' }, tall: 1, speed: .28, wobble: 0, gait: { step: 40, reach: 0, lift: 0, bounce: 7, sway: 6, hip: 5, arm: 16 }, quiet: .5 },
  toddler: { rig: { age: 'toddler' }, tall: 1, speed: .5, wobble: 1, gait: { step: 50, reach: 13, lift: 13, bounce: 4, sway: 8, hip: 4, arm: 4 }, quiet: .8 },
  little: { rig: {}, tall: 1, speed: 1, wobble: 0, quiet: 1 },
  school: { rig: { grow: 1 }, tall: 1, speed: 1.1, wobble: 0, quiet: 1 },
  teen: { rig: { age: 'teen', grow: 1 }, tall: 1, speed: .9, wobble: 0, quiet: .85 },
  grown: { rig: { age: 'grown', grow: 1 }, tall: 1, speed: .95, wobble: 0, quiet: .8 } };

class Person {
  constructor(kind, age, n = 0, at = {}) {
    Object.assign(this, { kind, age, n, t: n * 7.3, x: 800, y: 650, k: null, base: LIB.calm, from: LIB.calm, to: LIB.calm, since: 0, takes: .01, ease: 's', path: [], go: 0, heading: 0, dist: 0, jumps: [], wear: null, bag: false, sits: age === 'baby', lies: false, flat: false, eye: null, blink: 1 + n, face: null, act: null, hold: null, near: null, far: null, dizzy: 0, wrap: null, depth: null, shown: 1, turn: 0 }, at);
    this.s = Object.fromEntries(['tail', 'eL', 'eR', 'sc', 'hT', 'hY', 'lift', 'hat', 'spin'].map(q => [q, { x: 0, v: 0 }])); this.last = { x: this.x, y: this.y, a: 0, yaw: 0 };
  }
  get temper() { return TEMPER[this.kind]; } get years() { return YEARS[this.age]; }
  get size() { return (this.k ?? sizeAt(this.y)) * RIG.bodySize(this.years.rig.age ?? 'little') * this.years.tall; }
  /* Take on a pose. The same pose twice changes nothing. */
  be(p, takes = .35, ease = 's') { const q = this.sits && !p.hipY ? sitP(p) : p; if (this.asked === p && this.wasSitting === this.sits) return this; this.asked = p; this.wasSitting = this.sits; this.from = this.base; this.to = q; this.since = this.t; this.takes = Math.max(.01, takes * this.temper.slow); this.ease = ease; return this; }
  walk(x, y, then = null, hurry = 1) { this.path = [{ x, y }]; this.then = then; this.hurry = hurry; return this; }
  stop() { this.path = []; this.then = null; return this; }
  place(x, y, k = null) { this.x = x; this.y = y; this.k = k; this.path = []; this.go = 0; this.last.x = x; this.last.y = y; return this; }
  hop(h = 16, takes = .3) { if (!this.jumps.length) this.jumps.push([this.t, takes, h * this.temper.hop * (this.sits ? .4 : 1)]); return this; }
  joy() { return this.hop(18, .3); }
  get isWalking() { return this.path.length > 0; }
  /* A point on the head, in the room. */
  head(x = 0, y = -110) { const [a, b] = inHead(this.P ?? this.base, x, y); return [this.x + a * this.size, this.y + (b - (this.air ?? 0)) * this.size]; }
  step(dt) {
    this.t += dt; const t = this.t, T = this.temper, Yr = this.years, g = { ...T.gait, ...(Yr.gait ?? {}) }, u = EASE[this.ease](cl((t - this.since) / this.takes)), base = {}; for (const q of KEYS) base[q] = lerp(this.from[q], this.to[q], u); this.base = base; const P = { ...base }, b = Math.sin(t * (this.flat ? 1.7 : 2.5) + this.n);
    P.sq += b * (this.flat ? .02 : .012); P.headY += b * 1.1;
    let moving = 0; if (this.path.length) { const to = this.path[0], dx = to.x - this.x, dy = (to.y - this.y) / .38, far = Math.hypot(dx, dy), v = T.speed * Yr.speed * this.size * (this.hurry ?? 1) * Math.min(1, .35 + far / 90) * dt; let want = Math.atan2(dx, dy) * 57.3; if (Math.abs(want) < 150 && Math.abs(want) > 40) want = Math.sign(want) * Math.min(72, Math.abs(want)); while (want - this.heading > 200) want -= 360; while (want - this.heading < -200) want += 360; this.heading += (want - this.heading) * Math.min(1, dt * 9); if (far <= v || far < 2) { this.x = to.x; this.y = to.y; this.path.shift(); if (!this.path.length) { const f = this.then; this.then = null; f?.(); } } else { this.x += dx / far * v; this.y += dy / far * v * .38; } moving = 1; } else if (Math.abs(this.heading) > .5 && this.go < .05) this.heading = 0;
    this.go += (moving - this.go) * Math.min(1, dt * 9); const go = this.go; P.yaw = lerp(P.yaw, this.heading, go); P.headYaw = lerp(P.headYaw, this.heading * (Math.abs(this.heading) > 100 ? 1 : .68), go); if (!this.sits) P.fwd += (this.hurry > 1.3 ? 11 : 5) * go; if (Yr.wobble && !this.sits) { const w = Math.sin(t * 5.2) * (.5 + go); P.bend += w * 4; P.hipX += Math.sin(t * 5.2 + .6) * 3 * (.5 + go); P.ly += w * 9 - 14 * go; P.ry -= w * 9 + 14 * go; P.lx -= 12 * go; P.rx += 12 * go; }
    this.act?.(P, t, dt); this.jumps = this.jumps.filter(([a, d]) => t < a + d); const a = this.jumps.reduce((q, [s, d, h]) => q + h * 4 * cl((t - s) / d) * (1 - cl((t - s) / d)), 0) + (this.lift ?? 0), q = this.last, jumped = Math.hypot(this.x - q.x, this.y - q.y) > 90, f = Math.max(dt, .008) * 100, vx = jumped ? 0 : (this.x - q.x) / f, vy = jumped ? 0 : (P.headYaw - q.yaw) / f, va = (a - q.a) / f; if (!jumped) this.dist += Math.hypot(this.x - q.x, (this.y - q.y) / .38) / this.size; this.last = { x: this.x, y: this.y, a, yaw: P.headYaw }; this.air = a;
    const eye = typeof this.eye === 'function' ? this.eye() : this.eye; if (eye && !this.flat) { const [hx, hy] = [this.x + (P.headX + P.hipX) * this.size, this.y + (-111 + P.headY + P.hipY - a) * this.size], w = P.gaze > 0 ? P.gaze : .75; P.f_lookX = lerp(P.f_lookX, cl((eye[0] - hx) / 230 - Math.sin(P.headYaw / 57.3) * .75, -1, 1), w); P.f_lookY = lerp(P.f_lookY, cl((eye[1] - hy) / 190, -1, 1), w); if (!go && Math.abs(P.yaw) < 60) P.headYaw += cl((eye[0] - hx) / 14, -26, 26) * w * .8; }
    if (t > this.blink) { const c = Math.abs(t - this.blink - .085) / .085; if (c < 1) { P.f_open *= c; P.f_openL *= c; } if (t > this.blink + .17) this.blink = t + 1.4 + Math.random() * 3.2; }
    const s = this.s, soft = T.soft * Yr.quiet, wag = T.wag(t + this.n) * (this.flat ? .15 : 1); for (let i = 0; i < 4; i++) { const d = dt / 4; spring(s.tail, wag - vx * 9 - cl(vy, -4, 4) * 7, 90, 9, d); spring(s.lift, va * -.5, 120, 10, d); spring(s.eL, va * .35 * soft + vy * .12 * soft, 200, 10, d); spring(s.eR, va * .35 * soft - vy * .12 * soft, 200, 10, d); spring(s.sc, -vx * 9 - cl(vy, -4, 4) * 6 - P.bend * .8, 70, 6, d); spring(s.hT, -vx * 1.3 + P.bend * .15, 130, 12, d); spring(s.hY, va * 2.6, 170, 12, d); spring(s.hat, Math.max(0, -va) * 2.2, 150, 9, d); }
    this.P = P; this.gait = g; this.ph = this.dist / g.step; return this;
  }
  draw() {
    if (!this.P || this.shown < .02) return ''; const { x, y, P, go, ph, s, t } = this, g = this.gait, k = this.size, sit = this.sits, L = cl((760 - x) / 190, -1, 1), face = {}; for (const q of KEYS) if (q.startsWith('f_')) face[q.slice(2)] = P[q]; face.mo = Math.max(0, face.mo); face.smile = cl(face.smile);
    const st = p => { p = ((p % 1) + 1) % 1; if (p < g.stance) return [lerp(g.reach, -g.reach, p / g.stance), 0]; const u = (p - g.stance) / (1 - g.stance); return [lerp(-g.reach, g.reach, EASE.s(u)), Math.sin(Math.PI * u) * g.lift]; }, s0 = st(ph), s1 = st(ph + .5), w = Math.sin(Math.PI * 2 * ph) * go, bounce = Math.abs(Math.sin(Math.PI * 2 * ph)) * g.bounce * go, air = this.air + bounce, dangle = Math.min(1, this.air / 22) * (sit ? 0 : 1), sh = 1 - Math.min(.55, air / 130), side = Math.sign(P.roll) || 1, rl = Math.abs(P.roll) / 80, feet = sit ? 0 : go;
    const art = RIG.child(this.kind, { ...this.years.rig, ...(this.wear ? { wear: this.wear } : {}), bag: this.bag, noHat: this.noHat ?? false, yaw: P.yaw + this.turn, headYaw: P.headYaw + this.turn, tilt: P.tilt + s.hT.x - w * g.sway * .5, nod: P.nod, headX: P.headX, headY: P.headY + cl(s.hY.x, -9, 9) + bounce * .3, headSq: P.headSq, hipX: P.hipX + w * g.hip, hipY: P.hipY, bend: P.bend + w * g.sway, sq: P.sq + Math.cos(Math.PI * 4 * ph) * .025 * go, fwd: P.fwd, ear: [cl(P.earL + s.eL.x, -1.3, 1.1), cl(P.earR + s.eR.x, -1.3, 1.1)], tailUp: P.tailUp + cl(s.lift.x, -1, 1), tailSway: cl(s.tail.x, -34, 34), puff: P.puff, sway: cl(s.sc.x, -38, 38), hat: [P.hatY + cl(s.hat.x, 0, 16), P.hatR], sit: sit ? 1 : 0, kick: [P.kickL, P.kickR], stride: [s0[0] * feet + P.strideL, s1[0] * feet + P.strideR], lift: [s0[1] * feet - 9 * dangle + P.liftL, s1[1] * feet - 9 * dangle + P.liftR], hands: [[P.lx, P.lz - w * g.arm, P.ly - w * g.arm * .6], [P.rx, P.rz + w * g.arm, P.ry + w * g.arm * .6]], light: L, F: face, id: 'a' + this.n + '_', hold: this.hold?.(P, t) ?? '' });
    const star = orbit(t, this.dizzy, P), shade = this.flat || this.noShadow ? '' : `<g filter="url(#b6)">${EL(x + (x - 750) * .06 + side * rl * 95, y + 6, ((sit ? 88 : 72) + rl * 50) * k * sh, (sit ? 18 : 14) * k * sh, '#2A1438', `opacity="${r2(.5 * sh)}"`)}</g><g filter="url(#b3)">${EL(x, y + 1, ((sit ? 58 : 42) + rl * 62) * k * sh, (sit ? 11 : 8) * k * sh, '#2A1438', `opacity="${r2(.45 * sh * sh)}"`)}</g>`;
    const all = shade + `<g transform="translate(${r2(x)} ${r2(y - air * k)}) scale(${k.toFixed(3)}) rotate(${r2(P.roll)} ${side * 38} 0)">${star[0]}${this.far?.(P, t) ?? ''}${art}${star[1]}${this.near?.(P, t) ?? ''}</g>`; return fade(this.shown, this.wrap ? this.wrap(all) : all);
  }
}
