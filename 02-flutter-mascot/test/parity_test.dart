// The SVG and Flutter engines must draw the same thing. Fixture: node tools/make_parity_fixture.js
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_mascot/src/engine.dart';

import 'helpers.dart';

void main() {
  final base = loadRig(), looks = {'': base, for (final l in ['binoculars', 'glasses']) l: base.withLook(l)}, fixture = readJson('test/parity_fixture.json');

  void compare(List<DrawOp> ops, List<dynamic> expected, String where) {
    expect(ops.length, expected.length, reason: '$where: number of draw operations');
    for (var i = 0; i < ops.length; i++) {
      final o = ops[i], e = (expected[i] as List).cast<num>();
      expect(o.color & 0xFFFFFF, e[0], reason: '$where op $i colour');
      expect(o.width, closeTo(e[1], 1e-9), reason: '$where op $i stroke');
      expect(o.opacity, closeTo(e[2], 1e-5), reason: '$where op $i opacity');
      for (var k = 0; k < 6; k++) {
        expect(o.m[k], closeTo(e[3 + k], 1e-4), reason: '$where op $i matrix[$k]');
      }
      expect(o.path.p.length, e[9], reason: '$where op $i path size');
      var sum = 0.0;
      for (var k = 0; k < o.path.p.length; k++) {
        sum += o.path.p[k] * (1 + k % 7);
      }
      expect(sum, closeTo(e[10], 1e-2), reason: '$where op $i path');
    }
  }

  test('every state draws the same as the SVG engine', () {
    for (final p in fixture['poses'] as List) {
      final rig = looks[p['look']]!;
      compare(buildFrame(rig, evaluate(rig, p['id'] as String, (p['t'] as num).toDouble())), p['ops'] as List, '${p['look']} ${p['id']}@${p['t']}');
    }
  });

  test('interrupted transitions play the same as the SVG engine', () {
    final player = MascotPlayer(base, 'idle'), runs = (fixture['runs'] as List).iterator;
    for (final step in fixture['script'] as List) {
      player.setState(step[0] as String, looks[step[2]]);
      for (var i = 0; i < (step[1] as int); i++) {
        player.tick(1 / 60);
        if (i == step[1] - 1 || i == 3) {
          runs.moveNext();
          compare(buildFrame(player.rig, player.pose()), runs.current['ops'] as List, 'run ${step[0]} frame $i');
        }
      }
    }
  });
}
