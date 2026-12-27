import 'mascot_state.dart';

/// Maps what the app knows about a search to the mascot's state, following the pose brief.
///
/// Pure function: call it whenever something changes and pass the result to `PharmaMascot`.
MascotState mascotStateForSearch({
  required Duration elapsed,
  bool online = true,
  bool found = false,
  bool finishedWithoutResult = false,
  bool extended = false,

  /// Set when pharmacies have received the notification. The brief ties the magnifying-glass pose
  /// to this event; "about 30 s" is only the fallback.
  bool pharmaciesNotified = false,
}) {
  if (found) return MascotState.found;
  if (!online) return MascotState.offline;
  if (finishedWithoutResult) return MascotState.empty;
  if (extended) return MascotState.extend;
  if (elapsed >= const Duration(minutes: 2)) return MascotState.effort;
  if (pharmaciesNotified || elapsed >= const Duration(seconds: 30)) return MascotState.verify;
  if (elapsed >= const Duration(seconds: 10)) return MascotState.search;
  return MascotState.start;
}
