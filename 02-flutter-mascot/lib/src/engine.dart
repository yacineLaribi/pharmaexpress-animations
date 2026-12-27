/// Pharma Express mascot: rig engine. Mirrors `01-svg-mascot/mascot-engine.js` function by function.
///
/// * [evaluate]     channel values at time t of a state's loop
/// * [MascotPlayer] state machine with spring-blended, interruptible transitions
/// * [buildFrame]   flat list of draw operations, back to front
///
/// `test/parity_test.dart` checks both engines against each other. Change them together.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

const _tau = math.pi * 2, _rad = math.pi / 180;
double _sin(double x) => math.sin(x);
double _cos(double x) => math.cos(x);
double _clamp(double x, double a, double b) => x < a ? a : (x > b ? b : x);
double _lerp(double a, double b, double t) => a + (b - a) * t;

// ------------------------------------------------------------------ paths & matrices
const _mv = 0, _ln = 1, _cb = 2, _cl = 3;
const _count = [2, 2, 6, 0];

class RigPath {
  RigPath() : c = <int>[], p = <double>[];
  RigPath.from(this.c, this.p);

  factory RigPath.parse(String d) {
    final o = RigPath();
    var cmd = _mv, n = 0;
    for (final k in RegExp(r'[MLCZ]|-?[\d.]+(?:e-?\d+)?').allMatches(d)) {
      final s = k[0]!, i = 'MLCZ'.indexOf(s);
      if (i >= 0) {
        cmd = i;
        n = 0;
        if (i == _cl) o.c.add(_cl);
      } else {
        if (n % _count[cmd] == 0) o.c.add(cmd);
        o.p.add(double.parse(s));
        n++;
      }
    }
    return o;
  }

  final List<int> c;
  final List<double> p;
  ui.Path? _ui;

  RigPath m(double x, double y) {
    c.add(_mv);
    p
      ..add(x)
      ..add(y);
    return this;
  }

  RigPath l(double x, double y) {
    c.add(_ln);
    p
      ..add(x)
      ..add(y);
    return this;
  }

  RigPath b(double x1, double y1, double x2, double y2, double x, double y) {
    c.add(_cb);
    p
      ..add(x1)
      ..add(y1)
      ..add(x2)
      ..add(y2)
      ..add(x)
      ..add(y);
    return this;
  }

  RigPath z() {
    c.add(_cl);
    return this;
  }

  /// Cached, so parts that never deform are converted once for the life of the app.
  ui.Path toUi() {
    final ready = _ui;
    if (ready != null) return ready;
    final o = ui.Path();
    var j = 0;
    for (final k in c) {
      switch (k) {
        case _mv:
          o.moveTo(p[j], p[j + 1]);
        case _ln:
          o.lineTo(p[j], p[j + 1]);
        case _cb:
          o.cubicTo(p[j], p[j + 1], p[j + 2], p[j + 3], p[j + 4], p[j + 5]);
        default:
          o.close();
      }
      j += _count[k];
    }
    return _ui = o;
  }
}

typedef Mat = List<double>;
const Mat _identity = [1, 0, 0, 1, 0, 0];
Mat _mul(Mat a, Mat b) => [
      a[0] * b[0] + a[2] * b[1],
      a[1] * b[0] + a[3] * b[1],
      a[0] * b[2] + a[2] * b[3],
      a[1] * b[2] + a[3] * b[3],
      a[0] * b[4] + a[2] * b[5] + a[4],
      a[1] * b[4] + a[3] * b[5] + a[5],
    ];
Mat _t(double x, double y) => [1, 0, 0, 1, x, y];
Mat _s(double x, double y) => [x, 0, 0, y, 0, 0];
Mat _r(double deg) {
  final c = _cos(deg * _rad), s = _sin(deg * _rad);
  return [c, s, -s, c, 0, 0];
}

Mat _about(double x, double y, Mat m) => _mul(_mul(_t(x, y), m), _t(-x, -y));
Mat _chain(List<Mat> ms) => ms.reduce(_mul);
double _tiltOf(Mat m) => math.atan2(m[1], m[0]) / _rad;
_P _apply(Mat m, double x, double y) => _P(m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]);

class _P {
  const _P(this.x, this.y);
  final double x, y;
}

// ------------------------------------------------------------------ rig data
class Layer {
  Layer(Map<String, dynamic> j)
      : color = _hex((j['fill'] ?? j['stroke']) as String),
        width = _d(j['stroke'] == null ? 0 : j['w']),
        opacity = _d(j['o'] ?? 1),
        path = RigPath.parse(j['d'] as String);
  final int color;

  /// Outline width; 0 for a filled shape.
  final double width, opacity;
  final RigPath path;
}

class HandSprite {
  HandSprite(Map<String, dynamic> j)
      : x = _d(j['x']),
        y = _d(j['y']),
        rot = _d(j['rot']),
        s = _d(j['s']),
        tipX = _d((j['tip'] as List)[0]),
        tipY = _d((j['tip'] as List)[1]),
        layers = _layers(j['layers']);
  final double x, y, rot, s, tipX, tipY;
  final List<Layer> layers;
}

class ChannelSpec {
  ChannelSpec(List<dynamic> j)
      : rest = _d(j[0]),
        freq = _d(j[1]),
        damping = _d(j[2]),
        isAngle = j[3] != 0;
  final double rest, freq, damping;
  final bool isAngle;
}

class Track {
  Track(Map<String, dynamic> j)
      : v = _d(j['v'] ?? 0),
        time = [for (final k in j['k'] as List? ?? const []) _d((k as List)[0])],
        value = [for (final k in j['k'] as List? ?? const []) _d((k as List)[1])],
        ease = [for (final k in j['k'] as List? ?? const []) (k as List).length > 2 ? k[2] as String : 'io'],
        osc = [for (final o in j['o'] as List? ?? const []) [for (final x in o as List) _d(x)]];
  final double v;
  final List<double> time, value;
  final List<String> ease;
  final List<List<double>> osc;

  double at(double time0, double dur) {
    final t = ((time0 % dur) + dur) % dur;
    var out = v;
    if (time.isNotEmpty) {
      var i = 0;
      while (i < time.length - 2 && t >= time[i + 1]) {
        i++;
      }
      final x = _clamp((t - time[i]) / (time[i + 1] - time[i]), 0, 1);
      out = _lerp(value[i], value[i + 1], _ease(ease[i + 1], x));
    }
    for (final o in osc) {
      out += o[0] * _sin(_tau * (o[1] * t / dur + o[2]));
    }
    return out;
  }
}

double _ease(String e, double x) {
  switch (e) {
    case 'lin':
      return x;
    case 'in':
      return x * x;
    case 'out':
      return 1 - (1 - x) * (1 - x);
    case 'back':
      final y = x - 1;
      return 1 + 2.4 * y * y * y + 1.4 * y * y;
    default:
      return .5 - .5 * _cos(math.pi * x);
  }
}

class RigState {
  RigState(Map<String, dynamic> j)
      : dur = _d(j['dur']),
        phrase = j['phrase'] as String,
        handL = j['handL'] as String,
        handR = j['handR'] as String,
        ch = {for (final e in (j['ch'] as Map<String, dynamic>).entries) e.key: Track(e.value as Map<String, dynamic>)};
  RigState._(this.dur, this.phrase, this.handL, this.handR, this.ch);

  RigState _with(_Override? o) => o == null ? this : RigState._(dur, phrase, o.handL ?? handL, o.handR ?? handR, {...ch, ...o.ch});

  final double dur;
  final String phrase, handL, handR;
  final Map<String, Track> ch;
}

class _Override {
  _Override(Map<String, dynamic> j)
      : handL = j['handL'] as String?,
        handR = j['handR'] as String?,
        ch = {for (final e in (j['ch'] as Map<String, dynamic>).entries) e.key: Track(e.value as Map<String, dynamic>)};
  final String? handL, handR;
  final Map<String, Track> ch;
}

class Rig {
  Rig.fromJson(Map<String, dynamic> j)
      : size = _d(j['size']),
        parts = {for (final e in (j['parts'] as Map<String, dynamic>).entries) e.key: _layers(e.value)},
        hands = {for (final e in (j['hands'] as Map<String, dynamic>).entries) e.key: HandSprite(e.value as Map<String, dynamic>)},
        looks = {
          for (final e in (j['looks'] as Map<String, dynamic>? ?? const {}).entries)
            e.key: {for (final s in (e.value as Map<String, dynamic>).entries) s.key: _Override(s.value as Map<String, dynamic>)}
        },
        channels = {for (final e in (j['channels'] as Map<String, dynamic>).entries) e.key: ChannelSpec(e.value as List)},
        states = {for (final e in (j['states'] as Map<String, dynamic>).entries) e.key: RigState(e.value as Map<String, dynamic>)};
  Rig._(Rig base, this.states)
      : size = base.size,
        parts = base.parts,
        hands = base.hands,
        channels = base.channels,
        looks = base.looks;

  /// The rig with a look's overrides merged into its states. Null: the open-face base.
  Rig withLook(String? look) {
    final o = looks[look];
    if (o == null) return this;
    return Rig._(this, {for (final e in states.entries) e.key: e.value._with(o[e.key])});
  }

  final Map<String, Map<String, _Override>> looks;
  final double size;
  final Map<String, List<Layer>> parts;
  final Map<String, HandSprite> hands;
  final Map<String, ChannelSpec> channels;
  final Map<String, RigState> states;
}

double _d(Object? x) => (x as num).toDouble();
int _hex(String s) => 0xFF000000 | int.parse(s.length == 4 ? '${s[1]}${s[1]}${s[2]}${s[2]}${s[3]}${s[3]}' : s.substring(1), radix: 16);
List<Layer> _layers(Object? j) => [for (final l in j as List) Layer(l as Map<String, dynamic>)];

// ------------------------------------------------------------------ pose & player
class HandMix {
  const HandMix(this.name, this.amount);
  final String name;
  final double amount;
}

class Pose {
  Pose(this.ch, this.cape, this.hair, this.fx, this.handL, this.handR);
  final Map<String, double> ch;
  final double cape, hair, fx;
  final List<HandMix> handL, handR;
}

/// Pose of a state at loop time [t], ignoring transitions.
Pose evaluate(Rig rig, String id, double t) {
  final st = rig.states[id]!;
  final ch = {for (final e in rig.channels.entries) e.key: st.ch[e.key]?.at(t, st.dur) ?? e.value.rest};
  return Pose(ch, ch['capeF']! * t, ch['hairF']! * t, ch['fxF']! * t, [HandMix(st.handL, 1)], [HandMix(st.handR, 1)]);
}

class _HandSwap {
  _HandSwap(this.to);
  String? from;
  String to;
  double t = 1;

  void change(String next) {
    if (next == to) return;
    from = to;
    to = next;
    t = 0;
  }

  List<HandMix> get mix => t >= 1 || from == null ? [HandMix(to, 1)] : [HandMix(from!, _clamp(2 - 2 * t, 0, 1)), HandMix(to, _clamp(2 * t, 0, 1))];
}

/// Plays states. On a change, every channel's distance (and speed) relative to the new clip decays on a
/// damped spring, so motion stays continuous and can be interrupted at any moment.
class MascotPlayer {
  MascotPlayer(this.rig, this.id)
      : _l = _HandSwap(rig.states[id]!.handL),
        _r = _HandSwap(rig.states[id]!.handR) {
    value = Map.of(evaluate(rig, id, 0).ch);
    for (final n in rig.channels.keys) {
      _vel[n] = 0;
      _x0[n] = 0;
      _v0[n] = 0;
    }
  }

  Rig rig;
  String id;
  late final Map<String, double> value;
  final Map<String, double> _vel = {}, _x0 = {}, _v0 = {};
  final _HandSwap _l, _r;
  double _t = 0, _since = 1e3, _cape = 0, _hair = 0, _fx = 0;

  /// Go to a state, and optionally to another look of the same rig.
  void setState(String next, [Rig? look]) {
    if (next == id && (look == null || identical(look, rig))) return;
    rig = look ?? rig;
    final target = evaluate(rig, next, 0).ch;
    for (final n in rig.channels.keys) {
      var x = value[n]! - target[n]!;
      if (rig.channels[n]!.isAngle) x -= 360 * _round(x / 360); // shortest way round
      _x0[n] = x;
      _v0[n] = _vel[n]!;
    }
    _v0['squash'] = _v0['squash']! - .55; // small anticipation dip
    _v0['rootY'] = _v0['rootY']! + 150;
    _l.change(rig.states[next]!.handL);
    _r.change(rig.states[next]!.handR);
    id = next;
    _t = 0;
    _since = 0;
  }

  void tick(double dt) {
    if (dt <= 0) return;
    if (dt > .1) dt = .1;
    _t += dt;
    _since += dt;
    final st = rig.states[id]!;
    for (final e in rig.channels.entries) {
      final n = e.key, c = e.value, target = st.ch[n]?.at(_t, st.dur) ?? c.rest;
      final now = target + (_since < 3 ? spring(_x0[n]!, _v0[n]!, c.freq, c.damping, _since) : 0);
      var d = now - value[n]!;
      if (c.isAngle) d -= 360 * _round(d / 360);
      _vel[n] = d / dt;
      value[n] = now;
    }
    _cape += dt * value['capeF']!;
    _hair += dt * value['hairF']!;
    _fx += dt * value['fxF']!;
    _l.t = math.min(1, _l.t + dt / .22);
    _r.t = math.min(1, _r.t + dt / .22);
  }

  Pose pose() => Pose(value, _cape, _hair, _fx, _l.mix, _r.mix);
}

/// Same rounding as JavaScript's Math.round (half goes up), unlike Dart's round().
double _round(double x) => (x + .5).floorToDouble();

/// Closed-form damped spring from offset [x0] with velocity [v0].
double spring(double x0, double v0, double w, double z, double t) {
  if (z >= 1) return math.exp(-w * t) * (x0 + (v0 + w * x0) * t);
  final wd = w * math.sqrt(1 - z * z);
  return math.exp(-z * w * t) * (x0 * _cos(wd * t) + (v0 + z * w * x0) / wd * _sin(wd * t));
}

// ------------------------------------------------------------------ geometry
/// Smooth curve through points (uniform Catmull-Rom as cubics), appended to a path.
RigPath _curve(RigPath path, List<_P> pts, bool start) {
  final n = pts.length;
  if (start) {
    path.m(pts[0].x, pts[0].y);
  } else {
    path.l(pts[0].x, pts[0].y);
  }
  for (var i = 0; i < n - 1; i++) {
    final a = pts[i > 0 ? i - 1 : 0], b = pts[i], c = pts[i + 1], d = pts[i + 2 < n ? i + 2 : n - 1];
    path.b(b.x + (c.x - a.x) / 6, b.y + (c.y - a.y) / 6, c.x - (d.x - b.x) / 6, c.y - (d.y - b.y) / 6, c.x, c.y);
  }
  return path;
}

List<_P> _rev(List<_P> a) => a.reversed.toList(growable: false);

const _k = .5523;
const _ellipsePts = [
  _P(-1, 0), _P(-1, -_k), _P(-_k, -1), _P(0, -1), _P(_k, -1), _P(1, -_k), _P(1, 0), //
  _P(1, _k), _P(_k, 1), _P(0, 1), _P(-_k, 1), _P(-1, _k), _P(-1, 0),
];

RigPath _ellipse(double x, double y, double rx, double ry, double deg) {
  final c = _cos(deg * _rad), s = _sin(deg * _rad), p = RigPath();
  final q = [for (final a in _ellipsePts) _P(x + a.x * rx * c - a.y * ry * s, y + a.x * rx * s + a.y * ry * c)];
  p.m(q[0].x, q[0].y);
  for (var i = 1; i < 13; i += 3) {
    p.b(q[i].x, q[i].y, q[i + 1].x, q[i + 1].y, q[i + 2].x, q[i + 2].y);
  }
  return p.z();
}

class _Limb {
  _Limb(this.w, this.body, this.shade, this.crease, this.bend);
  final _P w;
  final RigPath body, shade, crease;
  final double bend;
}

const _cap = [[.99, .14], [.86, .51], [.5, .866], [0.0, 1.0]];

/// Two-segment limb: smooth silhouette, continuous cel shade on the side away from the light, elbow crease.
_Limb _limb(_P s, double a1, double l1, double a2, double l2, double r0, double r1, double r2, double round) {
  final ca = _cos(a1 * _rad), sa = _sin(a1 * _rad);
  final e = _P(s.x + l1 * ca, s.y + l1 * sa), w = _P(e.x + l2 * _cos(a2 * _rad), e.y + l2 * _sin(a2 * _rad));
  const n = 8;
  final u = math.min(round, .9 * l1) / l1, v = math.min(round, .7 * l2) / l2;
  final a = _P(_lerp(e.x, s.x, u), _lerp(e.y, s.y, u)), b = _P(_lerp(e.x, w.x, v), _lerp(e.y, w.y, v));
  final cx = <double>[], cy = <double>[], cr = <double>[];
  void push(double x, double y, double r) {
    cx.add(x);
    cy.add(y);
    cr.add(r);
  }

  for (final k in _cap) {
    push(s.x - ca * r0 * k[0], s.y - sa * r0 * k[0], r0 * k[1]);
  }
  for (var i = 0; i <= n; i++) {
    final t = i / n, f = (1 - t) * (1 - t), g = 2 * t * (1 - t), h = t * t;
    push(f * a.x + g * e.x + h * b.x, f * a.y + g * e.y + h * b.y, r1 + (r0 - r1) * u * (1 - t) * .5 + (r2 - r1) * v * t * .6);
  }
  push(_lerp(b.x, w.x, .5), _lerp(b.y, w.y, .5), _lerp(cr.last, r2, .55));
  push(w.x, w.y, r2);

  final pp = <_P>[], qq = <_P>[], s1 = <_P>[], s2 = <_P>[], len = cx.length;
  for (var i = 0; i < len; i++) {
    final p = i > 0 ? i - 1 : 0, q = i < len - 1 ? i + 1 : i;
    var dx = cx[q] - cx[p], dy = cy[q] - cy[p];
    var d = math.sqrt(dx * dx + dy * dy);
    if (d == 0) d = 1;
    dx /= d;
    dy /= d;
    var rp = cr[i], rq = cr[i];
    if (i > 3 && i < len - 1) {
      // keep the inner edge inside the bend's radius of curvature
      final ux = cx[i] - cx[p], uy = cy[i] - cy[p], wx = cx[q] - cx[i], wy = cy[q] - cy[i];
      final tu = math.atan2(ux * wy - uy * wx, ux * wx + uy * wy), lim = d / 2 / math.max(1e-6, tu.abs()) * .97;
      if (tu < 0) {
        rp = math.min(rp, lim);
      } else {
        rq = math.min(rq, lim);
      }
    }
    final nx = dy, ny = -dx, k = nx * .5 + ny * .866, fade = i < 3 ? 0.0 : (i == 3 ? .55 : 1.0);
    final sa1 = _clamp(k * 1.5, 0, 1) * fade, sb1 = _clamp(-k * 1.5, 0, 1) * fade;
    pp.add(_P(cx[i] + nx * rp, cy[i] + ny * rp));
    qq.add(_P(cx[i] - nx * rq, cy[i] - ny * rq));
    final ee = _lerp(rp, math.min(rp, cr[i] * .02), sa1), ff = _lerp(rq, math.min(rq, cr[i] * .02), sb1);
    s1.add(_P(cx[i] + nx * ee, cy[i] + ny * ee));
    s2.add(_P(cx[i] - nx * ff, cy[i] - ny * ff));
  }
  final body = _curve(_curve(RigPath(), pp, true), _rev(qq), false).z();
  final shade = _curve(_curve(RigPath(), pp, true), _rev(s1), false).z();
  _curve(_curve(shade, qq, true), _rev(s2), false).z();

  var turn = a2 - a1;
  turn -= 360 * _round(turn / 360);
  const mid = 4 + n ~/ 2;
  final i0 = turn < 0 ? pp[mid] : qq[mid], o0 = turn < 0 ? qq[mid] : pp[mid];
  final tx = cx[mid + 1] - cx[mid - 1], ty = cy[mid + 1] - cy[mid - 1];
  var tl = math.sqrt(tx * tx + ty * ty);
  if (tl == 0) tl = 1;
  final k1 = .16 * r1;
  _P x(double f, double g) => _P(_lerp(i0.x, o0.x, f) + tx / tl * g, _lerp(i0.y, o0.y, f) + ty / tl * g);
  final p1 = x(-.02, -k1), p2 = x(.24, -k1 * .9), p3 = x(.5, k1 * .4), p4 = x(.22, k1 * .5), p5 = x(-.02, k1);
  final crease = RigPath().m(p1.x, p1.y).b(p2.x, p2.y, p2.x, p2.y, p3.x, p3.y).b(p4.x, p4.y, p4.x, p4.y, p5.x, p5.y).z();
  return _Limb(w, body, shade, crease, _clamp((turn.abs() - 35) / 60, 0, 1));
}

/// Shoulders rise while the chest stays put; the coat tails (only seen in wide shots) flap with the cape.
RigPath _shoulders(RigPath path, double dy, double flap, double phase) {
  final p = path.p, q = List<double>.of(p);
  for (var i = 0; i < p.length; i += 2) {
    q[i + 1] += dy * _clamp((760 - p[i + 1]) / 130, 0, 1) * _clamp(((p[i] - 524).abs() - 60) / 130, 0, 1);
    if (flap != 0 && p[i + 1] > 1120) {
      final w = _clamp((p[i + 1] - 1120) / 230, 0, 1);
      q[i] += w * flap * 1.6 * _sin(_tau * (phase + p[i] * .0012));
      q[i + 1] += w * flap * _sin(_tau * (phase + p[i] * .003 + .2));
    }
  }
  return RigPath.from(path.c, q);
}

/// The top of the neck turns with the head, the collar end stays with the torso.
RigPath _neck(RigPath path, double headR) {
  final p = path.p, q = List<double>.of(p), m = _about(522, 520, _r(headR));
  for (var i = 0; i < p.length; i += 2) {
    final w = _clamp((566 - p[i + 1]) / 100, 0, 1), a = _apply(m, p[i], p[i + 1]);
    q[i] = _lerp(p[i], a.x, w);
    q[i + 1] = _lerp(p[i + 1], a.y, w);
  }
  return RigPath.from(path.c, q);
}

/// Hair tips lag, drift and catch the wind; the scalp stays put.
RigPath _hair(RigPath path, double hx, double hy, double amp, double phase, double fx) {
  final p = path.p, q = List<double>.filled(p.length, 0);
  for (var i = 0; i < p.length; i += 2) {
    final x = p[i], y = p[i + 1], dx = x - 520, dy = y - 275, r = math.sqrt(dx * dx + dy * dy), k = _clamp((r - 120) / 150, 0, 1), w = k * k;
    if (w == 0) {
      q[i] = x;
      q[i + 1] = y;
      continue;
    }
    final s = _sin(_tau * (phase + dx * .0011 + dy * .0017)), s2 = _sin(_tau * (phase + dy * .0024 + .3));
    q[i] = x + w * (hx + amp * s) - fx * 5 * w;
    q[i + 1] = y + w * (hy + amp * .6 * s2);
  }
  return RigPath.from(path.c, q);
}

// ------------------------------------------------------------------ frame
class DrawOp {
  DrawOp.fill(this.path, this.m, this.color, this.opacity)
      : isStroke = false,
        width = 0;
  DrawOp.stroke(this.path, this.m, this.color, this.width, this.opacity) : isStroke = true;
  final RigPath path;
  final Mat m;
  final int color;
  final bool isStroke;
  final double width, opacity;
}

const _mint = 0xFF4DE686, _ink = 0xFF393334, _white = 0xFFFFFFFF;
const _confettiColors = [_mint, 0xFF2AA793, 0xFFF7C35F, 0xFF52D3FF];
final _lens = _ellipse(0, 0, 64, 64, 0);
final _plus = RigPath.parse('M-5 -16L5 -16L5 -5L16 -5L16 5L5 5L5 16L-5 16L-5 5L-16 5L-16 -5L-5 -5Z');
final _pill = RigPath.parse('M-10 -8L10 -8C21 -8 21 8 10 8L-10 8C-21 8 -21 -8 -10 -8Z');
final _half = RigPath.parse('M0 -8L10 -8C21 -8 21 8 10 8L0 8Z');

class _Arm {
  _Arm(this.g, this.space, this.tilt, this.hand, this.scale, this.fat, this.mix);
  final _Limb g;
  final Mat space;
  final double tilt, hand, scale, fat;
  final List<HandMix> mix;
}

List<DrawOp> buildFrame(Rig rig, Pose pose) {
  final ops = <DrawOp>[], ch = pose.ch;
  double c(String n) => ch[n]!;
  void add(RigPath path, Mat m, int color, [double o = 1]) {
    if (o > .004) ops.add(DrawOp.fill(path, m, color, math.min(1, o)));
  }

  void line(RigPath path, Mat m, int color, double w, [double o = 1]) {
    if (o > .004) ops.add(DrawOp.stroke(path, m, color, w, math.min(1, o)));
  }

  void part(String n, Mat m, [double o = 1]) {
    for (final l in rig.parts[n]!) {
      final a = math.min(1, o) * l.opacity;
      if (l.width > 0) {
        line(l.path, m, l.color, l.width, a);
      } else {
        add(l.path, m, l.color, a);
      }
    }
  }

  // spaces
  final camZ = c('camZ'), shY = c('shY'), headR = c('headR'), lean = c('lean'), rootR = c('rootR');
  final cam = _chain([_t(512, 512), _s(camZ, camZ), _t(-c('camX'), -c('camY'))]);
  final squash = _clamp(c('squash'), .8, 1.2);
  final body = _chain([cam, _t(c('rootX'), c('rootY')), _about(524, 1150, _mul(_r(rootR), _s(2 - squash, squash)))]);
  final torso = _mul(body, _about(524, 1150, _r(lean)));
  final fx = c('faceX'), fy = c('faceY');
  final head = _chain([torso, _t(c('headX'), c('headY') + shY * .25), _about(522, 520, _mul(_r(headR), _s(c('headS'), c('headS'))))]);

  // speed lines, behind everything
  final speed = c('speed');
  if (speed > .01) {
    for (var i = 0; i < 7; i++) {
      final u = (pose.fx + i * .381966) % 1, y = 90.0 + ((i * 409) % 880), len = (150 + (i * 67) % 120) * _sin(math.pi * u), x = _lerp(1080, -260, u);
      line(RigPath().m(x, y).l(x + len, y), _identity, i.isOdd ? _mint : 0xFF36C991, 7.0 + (i % 3) * 3, .55 * speed * _sin(math.pi * u));
    }
  }
  final confetti = c('confetti');
  if (confetti > .01) {
    for (var i = 0; i < 22; i++) {
      final u = (pose.fx + i * .618034) % 1, x = 40 + (i * 233) % 950 + 26 * _sin(_tau * (u * 2 + i * .3)), y = _lerp(-60, 1080, u), k = .75 + (i % 3) * .22;
      final a = confetti * _clamp(8 * u, 0, 1) * _clamp(5 * (1 - u), 0, 1), m = _chain([_t(x, y), _r(360 * u * (i.isOdd ? 1 : -1) + i * 40), _s(k, k)]), f = _confettiColors[i % 4];
      if (i % 3 == 0) {
        add(_plus, m, f, a);
      } else {
        add(_pill, m, f, a);
        if (i % 3 == 1) add(_half, m, _white, a * .75);
      }
    }
  }

  // cape
  {
    final cr = (90 + c('capeR')) * _rad, dx = _cos(cr), dy = _sin(cr), len = c('capeL'), wide = c('capeW'), amp = c('capeA'), capeX = c('capeX');
    const n = 6, g = 5;
    final strands = <List<_P>>[];
    for (var i = 0; i <= n; i++) {
      final u = i / n, s = u * 2 - 1, ax = 524 + s * 236, ay = 588 - 20 * (1 - s * s) + shY * .8, col = <_P>[];
      final hx = 524 + capeX + dx * len + dy * s * wide, hy = 575 + dy * len - dx * s * wide;
      final qx = ax + dx * len * .42 + dy * s * wide * .1, qy = ay + dy * len * .42 - dx * s * wide * .1;
      for (var j = 0; j <= g; j++) {
        final v = j / g, a = (1 - v) * (1 - v), b = 2 * v * (1 - v);
        final w = 11 * amp * math.pow(v, 1.4) * _sin(_tau * (pose.cape - v * .75 + u * .8)), e = 7 * amp * v * _sin(_tau * (pose.cape + u * 1.7 + .3));
        col.add(_P(a * ax + b * qx + v * v * hx - dy * w + dx * e, a * ay + b * qy + v * v * hy + dx * w + dy * e));
      }
      strands.add(col);
    }
    RigPath sheet(int a, int b) {
      final p = _curve(RigPath(), strands[a], true);
      _curve(p, [for (var i = a; i <= b; i++) strands[i][g]], false);
      return _curve(p, _rev(strands[b]), false).z();
    }

    add(sheet(0, n), body, 0xFF0F8663);
    add(sheet(1, n - 1), body, 0xFF01493B);
    add(sheet(2, 3), body, 0xFF044F41);
  }

  // legs: always below the frame in close-ups, so they simply switch on
  final legs = c('legs');
  if (legs > .01) {
    for (final s in const ['R', 'L']) {
      final left = s == 'L', t2 = c('t2$s');
      final g = _limb(_P(left ? 455 : 592, 1190), c('t1$s'), c('g1$s'), t2, c('g2$s'), 80, 62, 44, 70);
      part('shoe', _chain([body, _t(g.w.x, g.w.y), _r(t2 - 90 + c('f$s') - 40), _s(1.15, 1.15), _t(4, 22)]));
      add(g.body, body, left ? 0xFF0A6651 : 0xFF075144);
      add(g.shade, body, left ? 0xFF075144 : 0xFF054539);
    }
    part('trousers', body);
  }

  // torso
  for (final n in const ['collarL', 'collarR', 'coat']) {
    for (final l in rig.parts[n]!) {
      add(_shoulders(l.path, shY, 5 * c('capeA'), pose.cape), torso, l.color);
    }
  }
  for (final l in rig.parts['neck']!) {
    add(_neck(l.path, headR), torso, l.color);
  }
  for (final n in const ['scrubsLow', 'scrubs', 'pocket', 'coatFold', 'button']) {
    part(n, torso);
  }
  part('logo', _mul(torso, _s(.8504, .8504)));

  // head
  void hair(String n) {
    for (final l in rig.parts[n]!) {
      add(_hair(l.path, c('hairX'), c('hairY'), c('hairA'), pose.hair, fx), head, l.color);
    }
  }

  hair('hairBack');
  Mat ear(double k) => _mul(head, _t(fx * k, fy * -6));
  final pBino = c('pBino');
  if (pBino > .5 && c('pGlass') < .5) part('strap', _mul(head, _t(511 + fx * 6, 311)));
  part('earL', ear(fx > 0 ? 10 : 16));
  part('earR', ear(fx < 0 ? 10 : 16));
  final skin = _mul(head, _t(fx * 5, 0));
  part('skin', skin);
  part('browShade', skin);
  part('beard', _mul(head, _t(fx * 7, fy * 4)));
  final face = _mul(head, _t(fx * 21, fy * 13));
  part('nose', _mul(face, _t(fx * 5, fy * 3)));
  part('chin', _mul(face, _t(-fx * 5, c('mO') * 9)));

  final open = _clamp(c('eye') * (1 - _clamp(c('blink'), 0, 1)), 0, 1.4), happy = _clamp(c('happy'), 0, 1);
  void eye(double cx, int side, Mat mm, {double lash = 6.2}) {
    const w = 32.0;
    final flip = side < 0 ? 1.0 : -1.0;
    double up(double x) => -(17 * open) * (1 - x * x) + 3 * (1 - open) * (1 - x * x) + 1;
    double lo(double x) => 13 * math.min(1, open) * (1 - x * x) + 3 * (1 - open) * (1 - x * x) + 1;
    final m = _chain([mm, _t(cx, 311), _s(flip, 1)]); // drawn for the left eye, mirrored for the right
    if (happy > .5) {
      line(_curve(RigPath(), const [_P(-29, 7), _P(-16, -7), _P(0, -12), _P(16, -7), _P(29, 7)], true), m, _ink, 8.5);
      return;
    }
    final top = <_P>[], bottom = <_P>[];
    for (var i = 0; i <= 8; i++) {
      final x = i / 4 - 1;
      top.add(_P(x * w, up(x)));
      bottom.add(_P(x * w, lo(x)));
    }
    add(_curve(_curve(RigPath(), top, true), _rev(bottom), false).z(), m, _white);
    void disc(double x0, double y0, double r, int color) {
      final q = RigPath();
      for (var i = 0; i < 24; i++) {
        final a = _tau * i / 24, x = x0 + r * _cos(a), n = _clamp(x / w, -1, 1), y = _clamp(y0 + r * _sin(a), up(n), lo(n));
        if (i == 0) {
          q.m(x, y);
        } else {
          q.l(x, y);
        }
      }
      add(q.z(), m, color);
    }

    if (open > .06) {
      final ix = _clamp(c('lookX'), -1, 1) * 10 * flip, iy = -1 + _clamp(c('lookY'), -1, 1) * 5;
      disc(ix, iy, 15.5, _ink);
      disc(ix + 5 * flip, iy - 6, 5, _white);
    }
    top[0] = const _P(-w - 3, 3);
    line(_curve(RigPath(), top, true), m, _ink, lash);
  }

  if (pBino < .98 || c('pGlass') > .5) {
    // hidden behind the binoculars otherwise
    eye(452, -1, face);
    eye(581, 1, face);
  }

  for (final s in const [-1.0, 1.0]) {
    final m = _chain([face, _t(s < 0 ? 455 : 583, 266 + c('browY') - (s > 0 ? c('browD') * 9 : 0)), _r(c('browA') * s), _s(-s, 1)]);
    add(RigPath().m(-39, 8).b(-24, -8, 4, -14, 37, -8).b(40, -6, 39, 4, 35, 7).b(8, 1, -18, 4, -39, 10).z(), m, _ink);
  }

  // mouth
  {
    final w = 47 * c('mW'), hc = c('mC') * 7, sk = c('mX') * 6, op = math.max(0.0, c('mO')), teeth = c('mT'), m = _mul(face, _t(520, 414));
    final y0 = -hc * .55 + sk * .5, y1 = -hc * .55 - sk, up = hc * .55 + 1, dn = up + op * 74;
    if (op < .08) line(RigPath().m(-w, y0).b(-w * .45, up + 2, w * .45, up + 2, w, y1), m, 0xFFC26A45, 6, 1 - op / .08);
    if (op > .02) {
      final o = _clamp(op / .08, 0, 1);
      RigPath lens(double a, double b) => RigPath().m(-w, y0).b(-w * .5, a, w * .5, a, w, y1).b(w * .72, b, -w * .72, b, -w, y0).z();
      _P q(double t) {
        final a = 1 - t;
        return _P(a * a * a * w + 3 * a * a * t * w * .72 - 3 * a * t * t * w * .72 - t * t * t * w, a * a * a * y1 + 3 * a * a * t * dn + 3 * a * t * t * dn + t * t * t * y0);
      }

      add(lens(up, dn), m, 0xFF4A1526, o);
      final a = q(.2), b = q(.5), d = q(.8), h = (b.y - up) * .42;
      add(
          RigPath()
              .m(a.x, a.y)
              .b(a.x * .6, b.y + (b.y - a.y) * .36, d.x * .6, b.y + (b.y - d.y) * .36, d.x, d.y)
              .b(d.x * .55, b.y - h, a.x * .55, b.y - h, a.x, a.y)
              .z(),
          m,
          0xFFB52A3A,
          o * _clamp(1.6 - teeth * .6, 0, 1));
      if (teeth > .02) add(lens(up, math.min(dn, up + (dn - up) * .42 * teeth)), m, _white, o * _clamp(teeth * 2, 0, 1));
    }
  }
  // the glasses sit on the nose: over eyes and brows, under the fringe
  final pGlass = c('pGlass'), glasses = _mul(face, _t(450, 302));
  if (pGlass > .01) {
    part('glassTint', glasses, pGlass);
    part('glassFrame', glasses, pGlass);
    part('glassShine', _mul(glasses, _t(fx * -5, 0)), pGlass);
  }
  hair('hairFront');

  // arms
  final grip = _chain([_t(c('headX'), c('headY') + shY * .25), _about(522, 520, _mul(_r(headR), _s(c('headS'), c('headS'))))]); // head, seen from the torso
  _Arm arm(String s, List<HandMix> mix) {
    final f = c('fat$s'), l1 = c('l1$s'), l2 = c('l2$s'), hold = _clamp(c('grab$s'), 0, 1);
    var a1 = c('a1$s'), a2 = c('a2$s'), h = c('h$s');
    final s0 = _P(292 - 42 * math.max(0, _sin(a1 * _rad)), 672 + shY);
    if (hold > .001) {
      // hand holds the binoculars: solve the arm so it follows the head
      final q = s == 'L' ? 1.0 : -1.0, p = _apply(grip, 511 - 294 * q + fx * 24, 473 + fy * 12), x = (q > 0 ? p.x : 1048 - p.x) - s0.x, y = p.y - s0.y;
      final d = _clamp(math.sqrt(x * x + y * y), (l1 - l2).abs() + 1, l1 + l2 - 1), b = math.atan2(y, x);
      final k = math.acos(_clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1));
      final t1 = b - k, t2 = math.atan2(d * _sin(b) - l1 * _sin(t1), d * _cos(b) - l1 * _cos(t1));
      double near(double from, double to) {
        final e = to - from;
        return from + (e - 360 * _round(e / 360)) * hold;
      }

      a1 = near(a1, t1 / _rad);
      a2 = near(a2, t2 / _rad);
      h = near(h, 299 + headR * q - a2);
    }
    final g = _limb(s0, a1, l1, a2, l2, 98 * math.min(1, .25 + .78 * f), 86 * f, 56 * (.35 + .65 * f), 92);
    return _Arm(g, s == 'L' ? torso : _mul(torso, const [-1, 0, 0, 1, 1048, 0]), a2, h, c('hs$s'), f, mix);
  }

  final left = arm('L', pose.handL), right = arm('R', pose.handR);

  // where a held prop sits: the finger tip of the given hand
  Mat tip(_Arm a, String name) {
    final h = rig.hands[name]!, k = h.s * a.scale;
    return _chain([a.space, _t(a.g.w.x, a.g.w.y), _r(a.tilt + a.hand), _t(-7, 0), _r(-h.rot), _s(k, k), _t(h.tipX - h.x, h.tipY - h.y), _s(1 / k, 1 / k), _r(h.rot)]);
  }

  // fingers on the binoculars go behind them, every other hand in front
  void drawHand(_Arm a, {required bool behind}) {
    for (final x in a.mix) {
      if ((x.name == 'bino') != behind) continue;
      final h = rig.hands[x.name]!, k = h.s * a.scale * (.82 + .18 * x.amount);
      final m = _chain([a.space, _t(a.g.w.x, a.g.w.y), _r(a.tilt + a.hand * x.amount), _t(-7, 0), _r(-h.rot), _s(k, k), _t(-h.x, -h.y)]);
      for (final l in h.layers) {
        add(l.path, m, l.color, x.amount >= 1 ? 1 : x.amount * 1.3);
      }
    }
  }

  void sleeve(_Arm a) {
    final w = a.g.w, f = .35 + .65 * a.fat, cs = _cos(a.tilt * _rad), sn = _sin(a.tilt * _rad);
    add(a.g.body, a.space, 0xFFF3F1FA);
    add(a.g.shade, a.space, 0xFFDCDEF2);
    add(a.g.crease, a.space, 0xFFC6CAE5, a.g.bend);
    for (final d in const [-38.0, -66.0]) {
      final o = 27 * f;
      add(_ellipse(w.x + d * cs - o * sn, w.y + d * sn + o * cs, 9, 10, a.tilt), a.space, 0xFFC3C8E3);
    }
    add(_ellipse(w.x, w.y, 15, 56 * f, a.tilt), a.space, 0xFFE9E8F8);
    add(_ellipse(w.x + 1.5 * cs, w.y + 1.5 * sn, 11.5, 49 * f, a.tilt), a.space, 0xFFA3ABCE);
  }

  sleeve(left);
  sleeve(right);
  drawHand(left, behind: true);
  drawHand(right, behind: true);

  // binoculars live in head space so they always stay on the eyes
  if (pBino > .01) {
    final k = _clamp(pBino, 0, 1.15), m = _chain([head, _t(511 + fx * 24, 311 + fy * 12 + (1 - k) * 90), _s(k, k)]);
    final lx = _clamp(c('lookX'), -1, 1), ly = _clamp(c('lookY'), -1, 1), dim = 1 - _clamp(c('lens'), 0, 1) * (1 - .55 * _clamp(c('blink'), 0, 1));
    part('bino', m, pBino * 2);
    part('binoIris', _mul(m, _t(lx * 9, ly * 7)), pBino * 2);
    part('binoDim', m, dim * _clamp(pBino, 0, 1));
    part('glint', _mul(m, _t(fx * -7 + lx * 2, 0)), pBino * 2);
  }

  final pCable = c('pCable'), pSheet = c('pSheet'), pLoupe = c('pLoupe'), pBox = c('pBox');
  Mat? plugM, sockM;
  if (pCable > .01) {
    final a = tip(left, 'pinch'), b = tip(right, 'pinch');
    plugM = _mul(a, _r(-_tiltOf(a)));
    sockM = _mul(b, _r(-_tiltOf(b)));
  }
  Mat? loupeM;
  if (pLoupe > .01) {
    final h = rig.hands['grip']!, k = right.scale * _clamp(pLoupe, 0, 1.12), w = right.g.w;
    final m = loupeM = _chain([right.space, _t(w.x, w.y), _r(right.tilt + right.hand), _t(-7, 0), _r(-h.rot), _s(h.s, h.s), _t(h.tipX - h.x, h.tipY - h.y), _s(k / h.s, k / h.s), _r(40), _t(0, -176)]);
    // lens first: the rim and the hand go over it
    final z = math.sqrt(m[0] * m[0] + m[1] * m[1]), e = _apply(face, 581, 311);
    final flat = _chain([_t(m[4], m[5]), _r(headR + lean + rootR), _s(z, z)]);
    final ox = _clamp((e.x - m[4]) * .5 / z, -16, 16), oy = _clamp((e.y - m[5]) * .5 / z, -14, 14);
    part('loupeGlass', m, pLoupe * 2);
    if (pBino > .5 && pGlass < .5) {
      final lens = _mul(flat, _t(ox * .5, oy * .5));
      part('bigLens', lens, pLoupe * 2);
      part('bigIris', _mul(lens, _t(_clamp(c('lookX'), -1, 1) * 12, _clamp(c('lookY'), -1, 1) * 9)), pLoupe * 2);
      part('loupeGlass', m, .1);
    } else if (pLoupe > .5) {
      eye(0, 1, _chain([flat, _t(ox, oy - 311 * 1.72), _s(1.72, 1.72)]), lash: 5);
    }
    if (pGlass > .5 && pLoupe > .5) {
      // the round lens, magnified
      add(_lens, flat, _mint, .45);
      line(_lens, flat, 0xFF12965A, 9);
    }
    part('loupeRim', m, pLoupe * 2);
    part('loupeShine', flat, .62 * _clamp(pLoupe, 0, 1));
  }
  void cable(Mat at, double sg, String end) {
    final k = _clamp(pCable, 0, 1.1), q = [camZ * k * sg, 0.0, 0.0, camZ * k, at[4], at[5]], sway = 9 * _sin(_tau * (pose.cape + (sg > 0 ? 0 : .4)));
    line(RigPath().m(-30, 0).b(-96, 8, -128, 96, -112 + sway, 210).b(-100 + sway, 300, -138, 420, -190, 560), q, 0xFF36C991, 15, pCable * 2);
    part(end, q, pCable * 2);
  }

  if (plugM != null) cable(plugM, 1, 'plug');
  if (pSheet > .01) {
    final m = tip(right, 'pinch'), k = _clamp(pSheet, 0, 1.12);
    part('sheet', _chain([_t(m[4], m[5]), _s(camZ * k, camZ * k), _r(9 + c('hR') * .8 + (rootR + lean) * .5), _t(0, 24)]), pSheet * 2);
  }
  if (loupeM != null) part('loupeHandle', loupeM, pLoupe * 2);
  if (pBox > .01) {
    final m = tip(right, 'pinch'), k = _clamp(pBox, 0, 1.12) * camZ;
    part('box', _chain([_t(m[4], m[5]), _s(k, k), _r(8 + headR * .6), _t(0, 14)]), pBox * 2);
  }
  if (sockM != null) cable(sockM, -1, 'socket');
  drawHand(left, behind: false);
  drawHand(right, behind: false);

  // accents
  void pop(String n, Mat m, double k) {
    if (k > .01) part(n, _mul(m, _s(k, k)), k * 1.6);
  }

  pop('drop', _mul(head, _t(650 + c('dropX'), 232 + c('dropY'))), c('drop'));
  final shine = c('shine');
  if (shine > .01 && pBino < .5) {
    final m = _chain([glasses, _t(-30, -30), _s(.72, .72), _r(45 * (1 - shine))]);
    pop('starGlow', m, shine);
    pop('star', m, shine);
  }
  pop('question', _chain([head, _t(760, 118), _r(10)]), c('quest'));
  pop('tick', _mul(head, _t(800, 190)), c('tickR'));
  pop('tick', _chain([head, _t(244, 190), _s(-1, 1)]), c('tickL'));
  final spark = c('spark');
  if (spark > .01 && plugM != null && sockM != null) {
    final x = (plugM[4] + sockM[4]) / 2, y = (plugM[5] + sockM[5]) / 2;
    for (var i = 0; i < 8; i++) {
      final a = _tau * (i + .5) / 8, r = 26 + 62 * (1 - spark), r1 = r + 30 * spark;
      line(RigPath().m(x + r * _cos(a), y + r * _sin(a)).l(x + r1 * _cos(a), y + r1 * _sin(a)), _identity, i.isOdd ? _mint : 0xFFF7C35F, 8, spark * 1.4);
    }
  }
  return ops;
}
