# 02: Flutter mascot (`pharma_mascot`)

Native widget drawn with `CustomPainter`. No third-party packages; one 128 KB asset for all nine states.
Written with Flutter 3.24.2; needs Dart 3.0 / Flutter 3.10 or later.

## Install

```yaml
dependencies:
  pharma_mascot:
    path: packages/pharma_mascot     # wherever you copy this folder
```

## Use

```dart
import 'package:pharma_mascot/pharma_mascot.dart';

await PharmaMascot.precache();                  // once, e.g. in main(); avoids an empty first frame

PharmaMascot(state: MascotState.search, size: 280)
Text(MascotState.search.phrase)
```

He wears his official mint glasses in every state. `look: MascotLook.binoculars` keeps the binoculars on his eyes all the time instead.
`MascotLook.openFace` has no glasses and is not official, so do not ship it.

Change `state` and he moves on from wherever he is. Without `size` he fills the largest square available.

### Drive it from the search

```dart
final state = mascotStateForSearch(
  elapsed: stopwatch.elapsed,
  pharmaciesNotified: order.notified,           // the brief's trigger for the magnifying glass
  extended: order.radiusExtended,
  finishedWithoutResult: order.isEmpty,
  found: order.hasPharmacy,
  online: hasNetwork,
);
```

Priority: found, offline, empty, extended, then elapsed time (0 s, 10 s, 30 s, 2 min). Rebuild every second or so while searching.

| Parameter | Default | |
|---|---|---|
| `state` | required | `MascotState` |
| `look` | `MascotLook.glasses` | See above |
| `size` | fills | Side of the square |
| `animate` | `true` | `false` freezes him and stops the ticker |
| `speed` | `1` | Playback speed |
| `semanticLabel` | the phrase | Read by screen readers |

- System "reduce motion" shows a still pose and stops the ticker.
- The background is transparent. He is cropped at the waist, so sit the widget on an edge (card, bottom sheet, screen bottom).
- He stops when `TickerMode` is off, as in a covered route.

## Example

```bash
cd example
flutter run -d chrome          # to run on a phone first: flutter create --platforms=android,ios .
```

## Tests

```bash
flutter test
```

| File | Proves |
|---|---|
| `parity_test.dart` | Draws the same as the SVG engine: 162 poses and 24 frames of interrupted transitions, in all three looks |
| `motion_test.dart` | Loops close, none of the 72 state changes jumps, transitions settle, the glasses never come off, the timeline follows the brief |
| `widget_test.dart` | State changes, disposal, reduced motion, semantics, layout |
| `golden_test.dart` | Pictures of every state: one per look, `test/goldens/states_<look>.png` |

Refresh the picture after an intended change with `flutter test --update-goldens test/golden_test.dart`.
