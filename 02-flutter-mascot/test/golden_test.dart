// Pictures drawn by Flutter itself. Refresh after an intended change: flutter test --update-goldens test/golden_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_mascot/pharma_mascot.dart';

void main() {
  for (final look in MascotLook.values) {
    testWidgets('all states, ${look.name}', (t) async {
      t.view.physicalSize = const Size(1200, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.runAsync(PharmaMascot.precache);
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true), // representative still of each state
          child: ColoredBox(
            color: const Color(0xFFEEFAF4),
            child: GridView.count(crossAxisCount: 3, children: [for (final s in MascotState.values) PharmaMascot(state: s, look: look)]),
          ),
        ),
      ));
      await t.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/states_${look.name}.png'));
    });
  }
}
