import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_mascot/pharma_mascot.dart';

void main() {
  Widget host(MascotState s, {bool reduced = false, bool animate = true, double? size = 200}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Directionality(textDirection: TextDirection.ltr, child: Center(child: PharmaMascot(state: s, size: size, animate: animate))),
      );
  Future<void> load(WidgetTester t) => t.runAsync(PharmaMascot.precache);

  testWidgets('animates, changes state and disposes cleanly', (t) async {
    await load(t);
    await t.pumpWidget(host(MascotState.start));
    expect(t.binding.hasScheduledFrame, isTrue);
    for (final s in MascotState.values) {
      await t.pumpWidget(host(s));
      await t.pump(const Duration(milliseconds: 90));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('stops ticking with reduced motion or animate: false', (t) async {
    await load(t);
    await t.pumpWidget(host(MascotState.search, reduced: true));
    await t.pump();
    expect(t.binding.transientCallbackCount, 0);
    await t.pumpWidget(host(MascotState.search));
    await t.pump();
    expect(t.binding.transientCallbackCount, greaterThan(0));
    await t.pumpWidget(host(MascotState.search, animate: false));
    await t.pump();
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('speaks the phrase and fits its constraints', (t) async {
    await load(t);
    final handle = t.ensureSemantics();
    await t.pumpWidget(host(MascotState.empty, size: 160));
    expect(t.getSize(find.byType(CustomPaint).last), const Size(160, 160));
    expect(find.bySemanticsLabel(MascotState.empty.phrase), findsOneWidget);
    await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: Center(child: SizedBox(width: 300, height: 120, child: host(MascotState.empty, size: null)))));
    expect(t.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('switches look while running and keeps the official one by default', (t) async {
    await load(t);
    await t.pumpWidget(host(MascotState.verify));
    expect(t.widget<PharmaMascot>(find.byType(PharmaMascot)).look, MascotLook.glasses);
    for (final look in [MascotLook.openFace, MascotLook.binoculars, MascotLook.glasses]) {
      await t.pumpWidget(MediaQuery(data: const MediaQueryData(), child: Directionality(textDirection: TextDirection.ltr, child: Center(child: PharmaMascot(state: MascotState.verify, look: look, size: 200)))));
      await t.pump(const Duration(milliseconds: 200));
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
  });
}
