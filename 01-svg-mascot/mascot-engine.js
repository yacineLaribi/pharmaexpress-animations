/*
 * Pharma Express mascot: rig engine (no dependencies).
 *
 *   evaluate(state, t)      -> channel values at time t of a state's loop
 *   Player                  -> state machine with spring-blended, interruptible transitions
 *   buildFrame(rig, pose)   -> flat list of draw operations, back to front
 *
 * The Dart port (02-flutter-mascot/lib/src/engine.dart) mirrors this file function by
 * function. tools/parity checks that both produce the same numbers.
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.MascotEngine = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';
  const M = 0, L = 1, C = 2, Z = 3, TAU = Math.PI * 2, RAD = Math.PI / 180;
  const sin = Math.sin, cos = Math.cos, clamp = (x, a, b) => x < a ? a : x > b ? b : x, lerp = (a, b, t) => a + (b - a) * t;

  // ---------------------------------------------------------------- paths & matrices
  class Path {
    constructor() { this.c = []; this.p = []; }
    m(x, y) { this.c.push(M); this.p.push(x, y); return this; }
    l(x, y) { this.c.push(L); this.p.push(x, y); return this; }
    b(a, b, c, d, x, y) { this.c.push(C); this.p.push(a, b, c, d, x, y); return this; }
    z() { this.c.push(Z); return this; }
  }
  const COUNT = [2, 2, 6, 0];
  function parse(d) {
    const o = new Path(), re = /[MLCZ]|-?[\d.]+(?:e-?\d+)?/g; let k, cmd = M, n = 0;
    while ((k = re.exec(d))) {
      const i = 'MLCZ'.indexOf(k[0]);
      if (i >= 0) { cmd = i; n = 0; if (i === Z) o.c.push(Z); } else { if (n % COUNT[cmd] === 0) o.c.push(cmd); o.p.push(+k[0]); n++; }
    }
    return o;
  }
  const I = [1, 0, 0, 1, 0, 0];
  const mul = (a, b) => [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3], a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]];
  const T = (x, y) => [1, 0, 0, 1, x, y], Sc = (x, y) => [x, 0, 0, y, 0, 0], R = (deg) => { const c = cos(deg * RAD), s = sin(deg * RAD); return [c, s, -s, c, 0, 0]; };
  const about = (x, y, m) => mul(mul(T(x, y), m), T(-x, -y));
  const chain = (...ms) => ms.reduce(mul);

  // ---------------------------------------------------------------- channel evaluation
  const EASE = {
    io: (x) => .5 - .5 * cos(Math.PI * x), lin: (x) => x, in: (x) => x * x, out: (x) => 1 - (1 - x) * (1 - x),
    back: (x) => { const y = x - 1; return 1 + 2.4 * y * y * y + 1.4 * y * y; },
  };
  function evalChannel(ch, t, dur) {
    t = ((t % dur) + dur) % dur;
    let v = ch.v || 0; const k = ch.k;
    if (k) {
      let i = 0; while (i < k.length - 2 && t >= k[i + 1][0]) i++;
      const a = k[i], b = k[i + 1], x = clamp((t - a[0]) / (b[0] - a[0]), 0, 1);
      v = lerp(a[1], b[1], EASE[b[2] || 'io'](x));
    }
    if (ch.o) for (const o of ch.o) v += o[0] * sin(TAU * (o[1] * t / dur + o[2]));
    return v;
  }
  /** The rig with a look's overrides merged into its states. No look, or an unknown one: the open-face base. */
  function withLook(rig, look) {
    const o = rig.looks && rig.looks[look]; if (!o) return rig;
    const states = {}; for (const n in rig.states) { const s = rig.states[n], b = o[n] || {}; states[n] = Object.assign({}, s, b, { ch: Object.assign({}, s.ch, b.ch) }); }
    const out = Object.assign({}, rig, { states }); Object.defineProperty(out, '_c', { value: compile(rig), enumerable: false }); return out;
  }
  const PHASES = [['capeF', 'cape'], ['hairF', 'hair'], ['fxF', 'fx']];

  /** Pose of a state at loop time t, ignoring transitions. Used for baking and tests. */
  function evaluate(rig, id, t) {
    const st = rig.states[id], ch = {};
    for (const n in rig.channels) ch[n] = st.ch[n] ? evalChannel(st.ch[n], t, st.dur) : rig.channels[n][0];
    const phase = {}; for (const [f, n] of PHASES) phase[n] = ch[f] * t;
    return { ch, phase, handL: [[st.handL, 1]], handR: [[st.handR, 1]] };
  }

  /**
   * Plays states. When the state changes we do not cross-fade two clips: we measure how far (and how
   * fast) each channel is from the new clip and let that offset decay on a damped spring. The new
   * clip is live from its first frame, velocity is continuous, and it can be interrupted any time.
   */
  class Player {
    constructor(rig, id) {
      this.rig = rig; this.names = Object.keys(rig.channels); this.phase = { cape: 0, hair: 0, fx: 0 };
      this.off = {}; this.val = {}; this.vel = {}; this.id = id; this.t = 0; this.since = 1e3; this.hands = { L: [null, rig.states[id].handL], R: [null, rig.states[id].handR] }; this.handT = { L: 1, R: 1 };
      const e = evaluate(rig, id, 0).ch;
      for (const n of this.names) { this.off[n] = [0, 0]; this.val[n] = e[n]; this.vel[n] = 0; }
    }
    /** Go to a state, and optionally to another look of the same rig. */
    set(id, rig = this.rig) {
      if (id === this.id && rig === this.rig) return;
      this.rig = rig;
      const next = evaluate(this.rig, id, 0).ch;
      for (const n of this.names) {
        let x = this.val[n] - next[n];
        if (this.rig.channels[n][3]) x -= 360 * Math.round(x / 360);        // shortest way round
        this.off[n] = [x, this.vel[n]];
      }
      this.off.squash[1] -= .55; this.off.rootY[1] += 150;                   // small anticipation dip
      for (const s of ['L', 'R']) { const h = this.rig.states[id]['hand' + s]; if (h !== this.hands[s][1]) { this.hands[s] = [this.hands[s][1], h]; this.handT[s] = 0; } }
      this.id = id; this.t = 0; this.since = 0;
    }
    tick(dt) {
      if (dt <= 0) return; dt = Math.min(dt, .1);
      this.t += dt; this.since += dt;
      const st = this.rig.states[this.id];
      for (const n of this.names) {
        const c = this.rig.channels[n], target = st.ch[n] ? evalChannel(st.ch[n], this.t, st.dur) : c[0];
        let x = 0; if (this.since < 3) x = spring(this.off[n][0], this.off[n][1], c[1], c[2], this.since);
        let d = target + x - this.val[n]; if (c[3]) d -= 360 * Math.round(d / 360);
        this.vel[n] = d / dt; this.val[n] = target + x;
      }
      for (const [f, n] of PHASES) this.phase[n] += dt * this.val[f];
      for (const s of ['L', 'R']) this.handT[s] = Math.min(1, this.handT[s] + dt / .22);
    }
    pose() {
      const h = (s) => { const u = this.handT[s], [a, b] = this.hands[s]; return u >= 1 || !a ? [[b, 1]] : [[a, clamp(2 - 2 * u, 0, 1)], [b, clamp(2 * u, 0, 1)]]; };
      return { ch: this.val, phase: this.phase, handL: h('L'), handR: h('R') };
    }
  }
  /** Closed-form damped spring from offset x0 with velocity v0. */
  function spring(x0, v0, w, z, t) {
    if (z >= 1) return Math.exp(-w * t) * (x0 + (v0 + w * x0) * t);
    const wd = w * Math.sqrt(1 - z * z);
    return Math.exp(-z * w * t) * (x0 * cos(wd * t) + (v0 + z * w * x0) / wd * sin(wd * t));
  }

  // ---------------------------------------------------------------- geometry
  /** Smooth closed/open curve through points (uniform Catmull-Rom as cubics), appended to a path. */
  function curve(path, pts, start) {
    const n = pts.length; if (start) path.m(pts[0][0], pts[0][1]); else path.l(pts[0][0], pts[0][1]);
    for (let i = 0; i < n - 1; i++) {
      const a = pts[i ? i - 1 : 0], b = pts[i], c = pts[i + 1], d = pts[i + 2 < n ? i + 2 : n - 1];
      path.b(b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6, c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, c[0], c[1]);
    }
    return path;
  }
  function ellipse(x, y, rx, ry, deg) {
    const p = new Path(), c = cos(deg * RAD), s = sin(deg * RAD), k = .5523, q = (u, v) => [x + u * rx * c - v * ry * s, y + u * rx * s + v * ry * c];
    const S = [[-1, 0], [-1, -k], [-k, -1], [0, -1], [k, -1], [1, -k], [1, 0], [1, k], [k, 1], [0, 1], [-k, 1], [-1, k], [-1, 0]].map((a) => q(a[0], a[1]));
    p.m(S[0][0], S[0][1]); for (let i = 1; i < 13; i += 3) p.b(S[i][0], S[i][1], S[i + 1][0], S[i + 1][1], S[i + 2][0], S[i + 2][1]);
    return p.z();
  }
  const CAP = [[.99, .14], [.86, .51], [.5, .866], [0, 1]];
  /** Two-segment limb: smooth silhouette, continuous cel shade on the side away from the light, elbow crease. */
  function limb(S, a1, l1, a2, l2, r0, r1, r2, round) {
    const ca = cos(a1 * RAD), sa = sin(a1 * RAD), E = [S[0] + l1 * ca, S[1] + l1 * sa], W = [E[0] + l2 * cos(a2 * RAD), E[1] + l2 * sin(a2 * RAD)];
    const c = [], n = 8, u = Math.min(round, .9 * l1) / l1, v = Math.min(round, .7 * l2) / l2;
    const A = [lerp(E[0], S[0], u), lerp(E[1], S[1], u)], B = [lerp(E[0], W[0], v), lerp(E[1], W[1], v)];
    for (const [d, r] of CAP) c.push([S[0] - ca * r0 * d, S[1] - sa * r0 * d, r0 * r]);
    for (let i = 0; i <= n; i++) { const t = i / n, a = (1 - t) * (1 - t), b = 2 * t * (1 - t), d = t * t; c.push([a * A[0] + b * E[0] + d * B[0], a * A[1] + b * E[1] + d * B[1], r1 + (r0 - r1) * u * (1 - t) * .5 + (r2 - r1) * v * t * .6]); }
    const last = c[c.length - 1][2]; c.push([lerp(B[0], W[0], .5), lerp(B[1], W[1], .5), lerp(last, r2, .55)]); c.push([W[0], W[1], r2]);
    const P = [], Q = [], s1 = [], s2 = [], N = c.length;
    for (let i = 0; i < N; i++) {
      const o = c[i], p = c[i ? i - 1 : 0], q = c[i < N - 1 ? i + 1 : i]; let dx = q[0] - p[0], dy = q[1] - p[1]; const d = Math.sqrt(dx * dx + dy * dy) || 1; dx /= d; dy /= d;
      let rp = o[2], rq = o[2];
      if (i > 3 && i < N - 1) {                                             // keep the inner edge inside the bend's radius of curvature
        const ux = o[0] - p[0], uy = o[1] - p[1], wx = q[0] - o[0], wy = q[1] - o[1], tu = Math.atan2(ux * wy - uy * wx, ux * wx + uy * wy), R0 = d / 2 / Math.max(1e-6, Math.abs(tu));
        if (tu < 0) rp = Math.min(rp, R0 * .97); else rq = Math.min(rq, R0 * .97);
      }
      const nx = dy, ny = -dx, k = nx * .5 + ny * .866, fade = i < 3 ? 0 : i === 3 ? .55 : 1, a = clamp(k * 1.5, 0, 1) * fade, b = clamp(-k * 1.5, 0, 1) * fade;
      P.push([o[0] + nx * rp, o[1] + ny * rp]); Q.push([o[0] - nx * rq, o[1] - ny * rq]);
      const e = lerp(rp, Math.min(rp, o[2] * .02), a), f = lerp(rq, Math.min(rq, o[2] * .02), b); s1.push([o[0] + nx * e, o[1] + ny * e]); s2.push([o[0] - nx * f, o[1] - ny * f]);
    }
    const body = curve(new Path(), P, true); curve(body, Q.slice().reverse(), false); body.z();
    const shade = curve(new Path(), P, true); curve(shade, s1.slice().reverse(), false); shade.z(); curve(shade, Q, true); curve(shade, s2.slice().reverse(), false); shade.z();
    // crease: a tapered fold running from the inner elbow across the sleeve
    let turn = a2 - a1; turn -= 360 * Math.round(turn / 360);
    const mid = 4 + n / 2, I0 = turn < 0 ? P[mid] : Q[mid], O0 = turn < 0 ? Q[mid] : P[mid], bend = clamp((Math.abs(turn) - 35) / 60, 0, 1), tx = (c[mid + 1][0] - c[mid - 1][0]), ty = (c[mid + 1][1] - c[mid - 1][1]), tl = Math.sqrt(tx * tx + ty * ty) || 1, k1 = .16 * r1;
    const X = (f, g) => [lerp(I0[0], O0[0], f) + tx / tl * g, lerp(I0[1], O0[1], f) + ty / tl * g], p1 = X(-.02, -k1), p2 = X(.24, -k1 * .9), p3 = X(.5, k1 * .4), p4 = X(.22, k1 * .5), p5 = X(-.02, k1);
    const crease = new Path().m(p1[0], p1[1]).b(p2[0], p2[1], p2[0], p2[1], p3[0], p3[1]).b(p4[0], p4[1], p4[0], p4[1], p5[0], p5[1]).z();
    return { E, W, body, shade, crease, bend };
  }

  // ---------------------------------------------------------------- compiled parts (parsed once)
  function compile(rig) {
    if (rig._c) return rig._c;
    const lay = (a) => a.map((l) => ({ fill: l.fill, stroke: l.stroke, w: l.w, o: l.o === undefined ? 1 : l.o, path: parse(l.d) })), parts = {}, hands = {};
    for (const n in rig.parts) parts[n] = lay(rig.parts[n]);
    for (const n in rig.hands) hands[n] = Object.assign({}, rig.hands[n], { layers: lay(rig.hands[n].layers) });
    Object.defineProperty(rig, '_c', { value: { parts, hands }, enumerable: false });
    return rig._c;
  }

  // ---------------------------------------------------------------- frame
  function buildFrame(rig, pose) {
    const { parts, hands } = compile(rig), c = pose.ch, ph = pose.phase, ops = [];
    const add = (path, m, fill, o) => { if (o === undefined || o > .004) ops.push({ path, m, fill, o: o === undefined ? 1 : Math.min(1, o) }); };
    const line = (path, m, stroke, w, o) => { if (o === undefined || o > .004) ops.push({ path, m, stroke, w, o: o === undefined ? 1 : Math.min(1, o) }); };
    const part = (n, m, o = 1) => { for (const l of parts[n]) { const a = Math.min(1, o) * l.o; if (l.stroke) line(l.path, m, l.stroke, l.w, a); else add(l.path, m, l.fill, a); } };

    // spaces -------------------------------------------------------
    const cam = chain(T(512, 512), Sc(c.camZ, c.camZ), T(-c.camX, -c.camY));
    const squash = clamp(c.squash, .8, 1.2);
    const body = chain(cam, T(c.rootX, c.rootY), about(524, 1150, mul(R(c.rootR), Sc(2 - squash, squash))));
    const torso = mul(body, about(524, 1150, R(c.lean)));
    const fx = c.faceX, fy = c.faceY;
    const head = chain(torso, T(c.headX, c.headY + c.shY * .25), about(522, 520, mul(R(c.headR), Sc(c.headS, c.headS))));

    // speed lines, behind everything --------------------------------
    if (c.speed > .01) for (let i = 0; i < 7; i++) {
      const u = (ph.fx + i * .381966) % 1, y = 90 + ((i * 409) % 880), len = (150 + (i * 67) % 120) * sin(Math.PI * u), x = lerp(1080, -260, u);
      line(new Path().m(x, y).l(x + len, y), I, i % 2 ? '#4de686' : '#36c991', 7 + (i % 3) * 3, .55 * c.speed * sin(Math.PI * u));
    }

    if (c.confetti > .01) for (let i = 0; i < 22; i++) {
      const u = (ph.fx + i * .618034) % 1, x = 40 + (i * 233) % 950 + 26 * sin(TAU * (u * 2 + i * .3)), y = lerp(-60, 1080, u), k = .75 + (i % 3) * .22, a = c.confetti * clamp(8 * u, 0, 1) * clamp(5 * (1 - u), 0, 1);
      const m = chain(T(x, y), R(360 * u * (i % 2 ? 1 : -1) + i * 40), Sc(k, k)), f = ['#4de686', '#2aa793', '#f7c35f', '#52d3ff'][i % 4];
      if (i % 3 === 0) { add(PLUS, m, f, a); } else { add(PILL, m, f, a); if (i % 3 === 1) add(HALF, m, '#ffffff', a * .75); }
    }

    // cape ----------------------------------------------------------
    const cr = (90 + c.capeR) * RAD, dx = cos(cr), dy = sin(cr), N = 6, G = 5, strands = [];
    for (let i = 0; i <= N; i++) {
      const u = i / N, s = u * 2 - 1, ax = 524 + s * 236, ay = 588 - 20 * (1 - s * s) + c.shY * .8, col = [];
      const hx = 524 + c.capeX + dx * c.capeL + dy * s * c.capeW, hy = 575 + dy * c.capeL - dx * s * c.capeW;
      const qx = ax + dx * c.capeL * .42 + dy * s * c.capeW * .1, qy = ay + dy * c.capeL * .42 - dx * s * c.capeW * .1;
      for (let j = 0; j <= G; j++) {
        const v = j / G, a = (1 - v) * (1 - v), b = 2 * v * (1 - v), w = 11 * c.capeA * Math.pow(v, 1.4) * sin(TAU * (ph.cape - v * .75 + u * .8));
        const e = 7 * c.capeA * v * sin(TAU * (ph.cape * 1 + u * 1.7 + .3));
        col.push([a * ax + b * qx + v * v * hx - dy * w + dx * e, a * ay + b * qy + v * v * hy + dx * w + dy * e]);
      }
      strands.push(col);
    }
    const sheet = (a, b) => { const p = curve(new Path(), strands[a], true), hem = []; for (let i = a; i <= b; i++) hem.push(strands[i][G]); curve(p, hem, false); curve(p, strands[b].slice().reverse(), false); return p.z(); };
    add(sheet(0, N), body, '#0f8663'); add(sheet(1, N - 1), body, '#01493b'); add(sheet(2, 3), body, '#044f41');

    // legs: always below the frame in close-ups, so they simply switch on ----------------------------------------------------------
    if (c.legs > .01) for (const s of ['R', 'L']) {
      const g = limb([s === 'L' ? 455 : 592, 1190], c['t1' + s], c['g1' + s], c['t2' + s], c['g2' + s], 80, 62, 44, 70);
      part('shoe', chain(body, T(g.W[0], g.W[1]), R(c['t2' + s] - 90 + c['f' + s] - 40), Sc(1.15, 1.15), T(4, 22)));
      add(g.body, body, s === 'L' ? '#0a6651' : '#075144'); add(g.shade, body, s === 'L' ? '#075144' : '#054539');
    }

    if (c.legs > .01) part('trousers', body);

    // torso ---------------------------------------------------------
    const raise = (n) => { for (const l of parts[n]) add(shoulders(l.path, c.shY, 5 * c.capeA, ph.cape), torso, l.fill); };
    raise('collarL'); raise('collarR');
    raise('coat');
    for (const l of parts.neck) add(neck(l.path, c), torso, l.fill); part('scrubsLow', torso); part('scrubs', torso); part('pocket', torso); part('coatFold', torso); part('button', torso);
    part('logo', chain(torso, Sc(.8504, .8504)));

    // head ----------------------------------------------------------
    const H = (list, o) => { for (const l of list) add(deform(l.path, c, ph.hair, fx), head, l.fill, o); };
    H(parts.hairBack);
    const ear = (k) => mul(head, T(fx * k, fy * -6));
    if (c.pBino > .5 && c.pGlass < .5) part('strap', chain(head, T(511 + fx * 6, 311)));
    part('earL', ear(fx > 0 ? 10 : 16)); part('earR', ear(fx < 0 ? 10 : 16));
    const skin = mul(head, T(fx * 5, 0)); part('skin', skin); part('browShade', skin);
    const jaw = mul(head, T(fx * 7, fy * 4)); part('beard', jaw);
    const F = mul(head, T(fx * 21, fy * 13));
    part('nose', mul(F, T(fx * 5, fy * 3)));
    part('chin', mul(F, T(-fx * 5, c.mO * 9)));

    const open = clamp(c.eye * (1 - clamp(c.blink, 0, 1)), 0, 1.4), hap = clamp(c.happy, 0, 1);
    const eye = (cx, side, mm, k, plain) => {
      const w = 32, up = (x) => -(17 * open) * (1 - x * x) + 3 * (1 - open) * (1 - x * x) + 1, lo = (x) => 13 * Math.min(1, open) * (1 - x * x) + 3 * (1 - open) * (1 - x * x) + 1;
      const m = chain(mm, T(cx, 311), Sc(k * (side < 0 ? 1 : -1), k));                       // drawn for the left eye, mirrored for the right
      if (hap > .5) { line(curve(new Path(), [[-29, 7], [-16, -7], [0, -12], [16, -7], [29, 7]], true), m, '#393334', 8.5); return; }
      const U = [], D = []; for (let i = 0; i <= 8; i++) { const x = i / 4 - 1; U.push([x * w, up(x)]); D.push([x * w, lo(x)]); }
      const white = curve(new Path(), U, true); curve(white, D.slice().reverse(), false); add(white.z(), m, '#ffffff');
      const ix = clamp(c.lookX, -1, 1) * 10 * (side < 0 ? 1 : -1), iy = -1 + clamp(c.lookY, -1, 1) * 5, disc = (x0, y0, r, f) => {
        const q = new Path(); for (let i = 0; i < 24; i++) { const a = TAU * i / 24, x = x0 + r * cos(a), n = clamp(x / w, -1, 1), y = clamp(y0 + r * sin(a), up(n), lo(n)); if (i) q.l(x, y); else q.m(x, y); } add(q.z(), m, f);
      };
      if (open > .06) { disc(ix, iy, 15.5, '#393334'); disc(ix + 5 * (side < 0 ? 1 : -1), iy - 6, 5, '#ffffff'); }
      U[0] = [-w - 3, 3]; line(curve(new Path(), U, true), m, '#393334', plain ? 5 : 6.2);
    };
    if (c.pBino < .98 || c.pGlass > .5) { eye(452, -1, F, 1); eye(581, 1, F, 1); }                       // hidden behind the binoculars otherwise

    // brows
    for (const s of [-1, 1]) {
      const m = chain(F, T(s < 0 ? 455 : 583, 266 + c.browY * 1 - (s > 0 ? c.browD * 9 : 0)), R(c.browA * s), Sc(-s, 1));
      add(new Path().m(-39, 8).b(-24, -8, 4, -14, 37, -8).b(40, -6, 39, 4, 35, 7).b(8, 1, -18, 4, -39, 10).z(), m, '#393334');
    }

    // mouth
    const w = 47 * c.mW, cy = 414, hc = c.mC * 7, sk = c.mX * 6, op = Math.max(0, c.mO), mm = mul(F, T(520, cy));
    const yl = [-hc * .55 + sk * .5, -hc * .55 - sk], up = hc * .55 + 1, dn = up + op * 74;
    if (op < .08) line(new Path().m(-w, yl[0]).b(-w * .45, up + 2, w * .45, up + 2, w, yl[1]), mm, '#c26a45', 6, 1 - op / .08);
    if (op > .02) {
      const o = clamp(op / .08, 0, 1), lens = (a, b) => new Path().m(-w, yl[0]).b(-w * .5, a, w * .5, a, w, yl[1]).b(w * .72, b, -w * .72, b, -w, yl[0]).z();
      add(lens(up, dn), mm, '#4a1526', o);
      const q = (t, y0) => { const a = 1 - t; return [a * a * a * w + 3 * a * a * t * w * .72 - 3 * a * t * t * w * .72 - t * t * t * w, a * a * a * yl[1] + 3 * a * a * t * y0 + 3 * a * t * t * y0 + t * t * t * yl[0]]; };
      const A = q(.2, dn), B = q(.5, dn), D = q(.8, dn), h = (B[1] - up) * .42;
      add(new Path().m(A[0], A[1]).b(A[0] * .6, B[1] + (B[1] - A[1]) * .36, D[0] * .6, B[1] + (B[1] - D[1]) * .36, D[0], D[1]).b(D[0] * .55, B[1] - h, A[0] * .55, B[1] - h, A[0], A[1]).z(), mm, '#b52a3a', o * clamp(1.6 - c.mT * .6, 0, 1));
      if (c.mT > .02) add(lens(up, Math.min(dn, up + (dn - up) * .42 * c.mT)), mm, '#ffffff', o * clamp(c.mT * 2, 0, 1));
    }
    // the glasses sit on the nose: over eyes and brows, under the fringe
    const gm = chain(F, T(450, 302));
    if (c.pGlass > .01) { part('glassTint', gm, c.pGlass); part('glassFrame', gm, c.pGlass); part('glassShine', chain(gm, T(fx * -5, 0)), c.pGlass); }
    H(parts.hairFront);

    // arms ----------------------------------------------------------
    const mirror = [-1, 0, 0, 1, 1048, 0], arm = {};
    const grip = chain(T(c.headX, c.headY + c.shY * .25), about(522, 520, mul(R(c.headR), Sc(c.headS, c.headS))));   // head, seen from the torso
    for (const s of ['L', 'R']) {
      const sp = s === 'L' ? torso : mul(torso, mirror), f = c['fat' + s];
      let a1 = c['a1' + s], a2 = c['a2' + s], h = c['h' + s]; const l1 = c['l1' + s], l2 = c['l2' + s], gr = clamp(c['grab' + s], 0, 1), S0 = [292 - 42 * Math.max(0, sin(a1 * RAD)), 672 + c.shY];
      if (gr > .001) {                                                      // hand holds the binoculars: solve the arm so it follows the head
        const q = s === 'L' ? 1 : -1, p = apply(grip, 511 - 294 * q + fx * 24, 473 + fy * 12), X = (q > 0 ? p[0] : 1048 - p[0]) - S0[0], Y = p[1] - S0[1];
        const d = clamp(Math.sqrt(X * X + Y * Y), Math.abs(l1 - l2) + 1, l1 + l2 - 1), b = Math.atan2(Y, X), k = Math.acos(clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1));
        const t1 = b - k, t2 = Math.atan2(d * sin(b) - l1 * sin(t1), d * cos(b) - l1 * cos(t1)), near = (from, to) => { const e = to - from; return from + (e - 360 * Math.round(e / 360)) * gr; };
        const n1 = near(a1, t1 / RAD), n2 = near(a2, t2 / RAD); h = near(h, 299 + c.headR * q - n2); a1 = n1; a2 = n2;
      }
      const g = limb(S0, a1, l1, a2, l2, 98 * Math.min(1, .25 + .78 * f), 86 * f, 56 * (.35 + .65 * f), 92);
      arm[s] = { g, sp, tilt: a2, hand: h };
    }
    const drawHand = (s, behind) => {                                      // fingers on the binoculars go behind them, every other hand in front
      const { g, sp, tilt, hand } = arm[s];
      for (const [name, a] of pose['hand' + s]) {
        if ((name === 'bino') !== behind) continue;
        const h = hands[name], k = h.s * c['hs' + s] * (.82 + .18 * a);
        const m = chain(sp, T(g.W[0], g.W[1]), R(tilt + hand * a), T(-7, 0), R(-h.rot), Sc(k, k), T(-h.x, -h.y));
        for (const l of h.layers) add(l.path, m, l.fill, a >= 1 ? 1 : a * 1.3);
      }
    };
    // where a held prop sits: the finger tip of the given hand, in rig space
    const tip = (s, name) => { const { g, sp, tilt, hand } = arm[s], h = hands[name], k = h.s * c['hs' + s]; return chain(sp, T(g.W[0], g.W[1]), R(tilt + hand), T(-7, 0), R(-h.rot), Sc(k, k), T(h.tip[0] - h.x, h.tip[1] - h.y), Sc(1 / k, 1 / k), R(h.rot)); };
    const sleeve = (s) => {
      const { g, sp, tilt } = arm[s], W = g.W, f = .35 + .65 * c['fat' + s];
      add(g.body, sp, '#f3f1fa'); add(g.shade, sp, '#dcdef2'); add(g.crease, sp, '#c6cae5', g.bend);
      const along = (d, o) => [W[0] + d * cos(tilt * RAD) - o * sin(tilt * RAD), W[1] + d * sin(tilt * RAD) + o * cos(tilt * RAD)];
      for (const d of [-38, -66]) { const b = along(d, 27 * f); add(ellipse(b[0], b[1], 9, 10, tilt), sp, '#c3c8e3'); }
      add(ellipse(W[0], W[1], 15, 56 * f, tilt), sp, '#e9e8f8'); add(ellipse(W[0] + 1.5 * cos(tilt * RAD), W[1] + 1.5 * sin(tilt * RAD), 11.5, 49 * f, tilt), sp, '#a3abce');
    };

    // cable strands hang behind the hands
    let plugM, sockM;
    if (c.pCable > .01) {
      plugM = mul(tip('L', 'pinch'), R(-tiltOf(tip('L', 'pinch')))); sockM = mul(tip('R', 'pinch'), R(-tiltOf(tip('R', 'pinch'))));
    }
    const held = (s) => {
      if (s === 'R' && c.pSheet > .01) { const m = tip('R', 'pinch'), k = clamp(c.pSheet, 0, 1.12), a = tiltOf(m); part('sheet', chain([1, 0, 0, 1, m[4], m[5]], Sc(c.camZ * k, c.camZ * k), R(9 + c.hR * .8 + (c.rootR + c.lean) * .5), T(0, 24)), c.pSheet * 2); }
      if (s === 'R' && c.pLoupe > .01) {
        const m = loupeM(); part('loupeHandle', m, c.pLoupe * 2);
      }
      if (s === 'R' && c.pBox > .01) { const m = tip('R', 'pinch'), k = clamp(c.pBox, 0, 1.12) * c.camZ; part('box', chain([1, 0, 0, 1, m[4], m[5]], Sc(k, k), R(8 + c.headR * .6), T(0, 14)), c.pBox * 2); }
      if (c.pCable > .01) {
        const m = s === 'L' ? plugM : sockM, k = clamp(c.pCable, 0, 1.1), sg = s === 'L' ? 1 : -1, z = c.camZ;
        const q = [z * k * sg, 0, 0, z * k, m[4], m[5]], sway = 9 * sin(TAU * (ph.cape + (sg > 0 ? 0 : .4)));
        line(new Path().m(-30, 0).b(-96, 8, -128, 96, -112 + sway, 210).b(-100 + sway, 300, -138, 420, -190, 560), q, '#36c991', 15, c.pCable * 2);
        part(s === 'L' ? 'plug' : 'socket', q, c.pCable * 2);
      }
    };
    const loupeM = () => { const h = hands.grip, { g, sp, tilt, hand } = arm.R, k = c.hsR * clamp(c.pLoupe, 0, 1.12); return chain(sp, T(g.W[0], g.W[1]), R(tilt + hand), T(-7, 0), R(-h.rot), Sc(h.s, h.s), T(h.tip[0] - h.x, h.tip[1] - h.y), Sc(k / h.s, k / h.s), R(40), T(0, -176)); };

    sleeve('L'); sleeve('R'); drawHand('L', true); drawHand('R', true);
    // binoculars live in head space so they always stay on the eyes
    if (c.pBino > .01) {
      const k = clamp(c.pBino, 0, 1.15), m = chain(head, T(511 + fx * 24, 311 + fy * 12 + (1 - k) * 90), Sc(k, k)), dim = 1 - clamp(c.lens, 0, 1) * (1 - .55 * clamp(c.blink, 0, 1));
      part('bino', m, c.pBino * 2); part('binoIris', chain(m, T(clamp(c.lookX, -1, 1) * 9, clamp(c.lookY, -1, 1) * 7)), c.pBino * 2); part('binoDim', m, dim * clamp(c.pBino, 0, 1));
      part('glint', chain(m, T(fx * -7 + clamp(c.lookX, -1, 1) * 2, 0)), c.pBino * 2);
    }
    if (c.pLoupe > .01) {                                                      // lens first: the rim and the hand go over it
      const m = loupeM(), up2 = [m[0], m[1], m[2], m[3], m[4], m[5]], z = Math.sqrt(m[0] * m[0] + m[1] * m[1]);
      const e = apply(F, 581, 311), flat = chain(T(m[4], m[5]), R(c.headR + c.lean + c.rootR), Sc(z, z));
      const ox = clamp((e[0] - m[4]) * .5 / z, -16, 16), oy = clamp((e[1] - m[5]) * .5 / z, -14, 14);
      part('loupeGlass', up2, c.pLoupe * 2);
      if (c.pBino > .5 && c.pGlass < .5) { const L0 = chain(flat, T(ox * .5, oy * .5)); part('bigLens', L0, c.pLoupe * 2); part('bigIris', chain(L0, T(clamp(c.lookX, -1, 1) * 12, clamp(c.lookY, -1, 1) * 9)), c.pLoupe * 2); part('loupeGlass', up2, .1); }
      else if (c.pLoupe > .5) { eye(0, 1, chain(flat, T(ox, oy - 311 * 1.72), Sc(1.72, 1.72)), 1, true); }
      if (c.pGlass > .5 && c.pLoupe > .5) { add(LENS, flat, '#4de686', .45); line(LENS, flat, '#12965a', 9); }     // the round lens, magnified
      part('loupeRim', up2, c.pLoupe * 2); part('loupeShine', chain(flat, Sc(1, 1)), .62 * clamp(c.pLoupe, 0, 1));
    }
    held('L'); held('R'); drawHand('L', false); drawHand('R', false);

    // accents -------------------------------------------------------
    const pop = (n, m, k) => { if (k > .01) part(n, mul(m, Sc(k, k)), k * 1.6); };
    pop('drop', chain(head, T(650 + c.dropX, 232 + c.dropY)), c.drop);
    if (c.shine > .01 && c.pBino < .5) { const m = chain(gm, T(-30, -30), Sc(.72, .72), R(45 * (1 - c.shine))); pop('starGlow', m, c.shine); pop('star', m, c.shine); }
    pop('question', chain(head, T(760, 118), R(10)), c.quest);
    pop('tick', chain(head, T(800, 190)), c.tickR); pop('tick', chain(head, T(244, 190), Sc(-1, 1)), c.tickL);
    if (c.spark > .01 && plugM) {
      const x = (plugM[4] + sockM[4]) / 2, y = (plugM[5] + sockM[5]) / 2;
      for (let i = 0; i < 8; i++) { const a = TAU * (i + .5) / 8, r = 26 + 62 * (1 - c.spark); line(new Path().m(x + r * cos(a), y + r * sin(a)).l(x + (r + 30 * c.spark) * cos(a), y + (r + 30 * c.spark) * sin(a)), I, i % 2 ? '#4de686' : '#f7c35f', 8, c.spark * 1.4); }
    }
    return ops;
  }
  const LENS = ellipse(0, 0, 64, 64, 0);
  const PLUS = parse('M-5 -16L5 -16L5 -5L16 -5L16 5L5 5L5 16L-5 16L-5 5L-16 5L-16 -5L-5 -5Z'), PILL = parse('M-10 -8L10 -8C21 -8 21 8 10 8L-10 8C-21 8 -21 -8 -10 -8Z'), HALF = parse('M0 -8L10 -8C21 -8 21 8 10 8L0 8Z');
  const tiltOf = (m) => Math.atan2(m[1], m[0]) / RAD, apply = (m, x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];

  /** Shoulders rise while the chest stays put; the coat tails (only seen in wide shots) flap with the cape. */
  function shoulders(path, dy, flap, phase) {
    const o = new Path(), p = path.p, q = p.slice(); o.c = path.c;
    for (let i = 0; i < p.length; i += 2) q[i + 1] += dy * clamp((760 - p[i + 1]) / 130, 0, 1) * clamp((Math.abs(p[i] - 524) - 60) / 130, 0, 1);
    if (flap) for (let i = 0; i < p.length; i += 2) if (p[i + 1] > 1120) { const w = clamp((p[i + 1] - 1120) / 230, 0, 1); q[i] += w * flap * 1.6 * sin(TAU * (phase + p[i] * .0012)); q[i + 1] += w * flap * sin(TAU * (phase + p[i] * .003 + .2)); }
    o.p = q; return o;
  }

  /** The top of the neck turns with the head, the collar end stays with the torso. */
  function neck(path, c) {
    const o = new Path(), p = path.p, q = p.slice(), m = about(522, 520, R(c.headR)); o.c = path.c;
    for (let i = 0; i < p.length; i += 2) { const w = clamp((566 - p[i + 1]) / 100, 0, 1), a = apply(m, p[i], p[i + 1]); q[i] = lerp(p[i], a[0], w); q[i + 1] = lerp(p[i + 1], a[1], w); }
    o.p = q; return o;
  }

  /** Hair tips lag, drift and catch the wind; the scalp stays put. */
  function deform(path, c, phase, fx) {
    const o = new Path(); o.c = path.c; const p = path.p, q = new Array(p.length);
    for (let i = 0; i < p.length; i += 2) {
      const x = p[i], y = p[i + 1], dx = x - 520, dy = y - 275, r = Math.sqrt(dx * dx + dy * dy), k = clamp((r - 120) / 150, 0, 1), w = k * k;
      const s = sin(TAU * (phase + dx * .0011 + dy * .0017)), s2 = sin(TAU * (phase * 1 + dy * .0024 + .3));
      q[i] = x + w * (c.hairX + c.hairA * s) - fx * 5 * w; q[i + 1] = y + w * (c.hairY + c.hairA * .6 * s2);
    }
    o.p = q; return o;
  }

  function toD(path) {
    let s = '', j = 0; const p = path.p, r = (v) => Math.round(v * 10) / 10;
    for (const c of path.c) { if (c === Z) { s += 'Z'; continue; } s += 'MLC'[c]; for (let n = COUNT[c]; n--;) s += r(p[j++]) + (n ? ' ' : ''); }
    return s;
  }
  return { Player, withLook, evaluate, buildFrame, parse, toD, spring, evalChannel, Path };
});
