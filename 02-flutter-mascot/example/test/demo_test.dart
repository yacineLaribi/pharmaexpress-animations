import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_mascot/pharma_mascot.dart';
import 'package:pharma_mascot_example/main.dart';

void main() {
  testWidgets('chips change the state and the phrase', (t) async {
    t.view.physicalSize = const Size(430, 930);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(PharmaMascot.precache);
    await t.pumpWidget(const DemoApp());
    MascotState shown() => t.widget<PharmaMascot>(find.byType(PharmaMascot)).state;
    expect(shown(), MascotState.idle);
    // he stands on the control panel, and the panel sits on the bottom edge
    expect(t.getBottomLeft(find.byType(PharmaMascot)).dy, closeTo(t.getTopLeft(find.ancestor(of: find.byType(Wrap), matching: find.byType(Container)).first).dy, 1));
    expect(t.getBottomLeft(find.ancestor(of: find.byType(Wrap), matching: find.byType(Container)).first).dy, 930);
    await t.tap(find.text('offline'));
    await t.pump(const Duration(milliseconds: 400));
    expect(shown(), MascotState.offline);
    expect(find.text(MascotState.offline.phrase), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
