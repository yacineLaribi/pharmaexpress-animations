import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'engine.dart';
import 'mascot_state.dart';

/// The animated mascot. Change [state] at any time; he moves on from exactly where he is.
///
/// Square by nature: it takes the largest square that fits, or [size] if given.
class PharmaMascot extends StatefulWidget {
  const PharmaMascot({super.key, required this.state, this.look = MascotLook.glasses, this.size, this.animate = true, this.speed = 1, this.semanticLabel});

  final MascotState state;

  /// Defaults to the official look, with the glasses.
  final MascotLook look;
  final double? size;

  /// False freezes the current pose.
  final bool animate;
  final double speed;

  /// Read by screen readers. Defaults to the state's phrase.
  final String? semanticLabel;

  /// Loads and parses the rig ahead of time, so the first frame is immediate.
  static Future<void> precache() async => _RigCache.load();

  @override
  State<PharmaMascot> createState() => _PharmaMascotState();
}

class _RigCache {
  static Rig? rig;
  static final Map<MascotLook, Rig> _looks = {};

  static Rig of(Rig base, MascotLook look) => _looks[look] ??= base.withLook(look.id);

  static Future<Rig>? _pending;

  static Future<Rig> load() => _pending ??= _load();

  static Future<Rig> _load() async {
    try {
      final text = await rootBundle.loadString('packages/pharma_mascot/assets/rig.json', cache: false);
      return rig = Rig.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      _pending = null; // allow a retry
      rethrow;
    }
  }
}

class _PharmaMascotState extends State<PharmaMascot> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _frame = ValueNotifier<int>(0);
  MascotPlayer? _player;
  Duration _last = Duration.zero;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    final ready = _RigCache.rig;
    if (ready != null) {
      _player = MascotPlayer(_RigCache.of(ready, widget.look), widget.state.id);
    } else {
      _RigCache.load().then((rig) {
        if (!mounted) return;
        setState(() => _player = MascotPlayer(_RigCache.of(rig, widget.look), widget.state.id));
        _sync();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(PharmaMascot old) {
    super.didUpdateWidget(old);
    final player = _player;
    if (player != null && (old.state != widget.state || old.look != widget.look)) {
      player.setState(widget.state.id, _RigCache.of(_RigCache.rig!, widget.look));
    }
    _sync();
  }

  void _sync() {
    final run = widget.animate && !_reduced && _player != null;
    if (run && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    _player!.tick(dt * widget.speed);
    _frame.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    return Semantics(
      image: true,
      label: widget.semanticLabel ?? widget.state.phrase,
      child: SizedBox.square(
        dimension: widget.size,
        child: AspectRatio(
          aspectRatio: 1,
          child: player == null
              ? null
              : RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    willChange: _ticker.isActive,
                    painter: _MascotPainter(player, _frame, still: _reduced ? widget.state : null, look: widget.look),
                  ),
                ),
        ),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.player, Listenable repaint, {this.still, required this.look}) : super(repaint: repaint);

  final MascotPlayer player;
  final MascotState? still;
  final MascotLook look;
  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Float64List _m = Float64List(16)
    ..[10] = 1
    ..[15] = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final pose = still == null ? player.pose() : evaluate(player.rig, still!.id, still!.stillTime);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / player.rig.size, size.height / player.rig.size);
    for (final op in buildFrame(player.rig, pose)) {
      final m = op.m, paint = op.isStroke ? _stroke : _fill;
      if (op.isStroke) _stroke.strokeWidth = op.width;
      paint.color = ui.Color(op.color).withAlpha((op.opacity * 255).round());
      _m[0] = m[0];
      _m[1] = m[1];
      _m[4] = m[2];
      _m[5] = m[3];
      _m[12] = m[4];
      _m[13] = m[5];
      canvas.save();
      canvas.transform(_m);
      canvas.drawPath(op.path.toUi(), paint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MascotPainter old) => old.player != player || old.still != still || old.look != look;
}
