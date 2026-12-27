import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_mascot/pharma_mascot.dart';
import 'package:pharma_mascot/src/engine.dart';

import 'helpers.dart';

void main() {
  for (final look in MascotLook.values) {
    group(look.name, () => _checks(loadRig().withLook(look.id), look));
  }
}

void _checks(Rig rig, MascotLook look) {

  test('every MascotState exists in the rig with the same phrase', () {
    expect(rig.states.keys.toSet(), MascotState.values.map((s) => s.id).toSet());
    for (final s in MascotState.values) {
      expect(rig.states[s.id]!.phrase, s.phrase);
      expect(s.stillTime, lessThan(rig.states[s.id]!.dur));
    }
  });

  final worn = switch (look) { MascotLook.glasses => 'pGlass', MascotLook.binoculars => 'pBino', MascotLook.openFace => null };
  if (worn != null) {
    test('the ${look.name} never come off, not even between states', () {
      final p = MascotPlayer(rig, 'idle');
      for (final id in rig.states.keys.toList().reversed) {
        p.setState(id);
        for (var i = 0; i < 150; i++) {
          p.tick(1 / 60);
          expect(p.value[worn], closeTo(1, 1e-9), reason: '$id frame $i');
        }
      }
    });
  }

  test('loops close without a jump', () {
    for (final id in rig.states.keys) {
      final dur = rig.states[id]!.dur, a = evaluate(rig, id, 0), b = evaluate(rig, id, dur - 1e-6);
      for (final n in a.ch.keys) {
        expect(b.ch[n]!, closeTo(a.ch[n]!, .01), reason: '$id.$n');
      }
      for (final phase in [b.cape, b.hair, b.fx]) {
        expect((phase - phase.round()).abs(), lessThan(1e-3), reason: '$id secondary motion');
      }
    }
  });

  test('no channel teleports during any of the 72 possible transitions, even when interrupted', () {
    const dt = 1 / 120;
    // a frame may cover at most this share of a channel's spring speed; a cut would be far above it
    for (final from in rig.states.keys) {
      for (final to in rig.states.keys.where((k) => k != from)) {
        final p = MascotPlayer(rig, from);
        for (var i = 0; i < 40; i++) {
          p.tick(dt);
        }
        final before = Map.of(p.value);
        p.setState(to);
        p.tick(dt);
        for (final n in before.keys) {
          final c = rig.channels[n]!;
          var gap = before[n]! - evaluate(rig, to, 0).ch[n]!, step = p.value[n]! - before[n]!;
          if (c.isAngle) {
            gap -= 360 * (gap / 360).round();
            step -= 360 * (step / 360).round();
          }
          expect(step.abs(), lessThanOrEqualTo(gap.abs() * .12 + (n == 'rootY' ? 3 : 0) + 2.5 + 0.0), reason: '$from -> $to: $n');
        }
        p.setState(from); // interrupt immediately
        for (var i = 0; i < 6; i++) {
          p.tick(dt);
        }
        expect(p.value.values.every((v) => v.isFinite), isTrue);
        buildFrame(rig, p.pose());
      }
    }
  });

  test('a transition settles on the target clip', () {
    final p = MascotPlayer(rig, 'idle')..setState('extend');
    for (var i = 0; i < 60 * 4; i++) {
      p.tick(1 / 60);
    }
    final target = evaluate(rig, 'extend', 4).ch;
    for (final n in target.keys) {
      var d = p.value[n]! - target[n]!;
      if (rig.channels[n]!.isAngle) d -= 360 * (d / 360).round();
      expect(d.abs(), lessThan(.05), reason: n);
    }
  });

  test('brief timeline maps to the right state', () {
    MascotState at(int s, {bool notified = false}) => mascotStateForSearch(elapsed: Duration(seconds: s), pharmaciesNotified: notified);
    expect(at(0), MascotState.start);
    expect(at(10), MascotState.search);
    expect(at(12, notified: true), MascotState.verify);
    expect(at(30), MascotState.verify);
    expect(at(120), MascotState.effort);
    expect(mascotStateForSearch(elapsed: const Duration(minutes: 3), extended: true), MascotState.extend);
    expect(mascotStateForSearch(elapsed: const Duration(minutes: 3), finishedWithoutResult: true), MascotState.empty);
    expect(mascotStateForSearch(elapsed: Duration.zero, online: false), MascotState.offline);
    expect(mascotStateForSearch(elapsed: Duration.zero, online: false, found: true), MascotState.found);
  });

  test('frame building cost', () {
    final p = MascotPlayer(rig, 'search'), w = Stopwatch();
    for (var i = 0; i < 900; i++) {
      if (i == 300) w.start();
      p.tick(1 / 60);
      buildFrame(rig, p.pose());
    }
    final us = w.elapsedMicroseconds / 600;
    // ignore: avoid_print
    print('tick + buildFrame: ${us.toStringAsFixed(0)} us per frame (JIT, this machine)');
    expect(us, lessThan(6000));
  });
}
