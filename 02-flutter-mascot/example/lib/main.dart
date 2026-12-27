import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pharma_mascot/pharma_mascot.dart';

const _ink = Color(0xFF072D2E), _mint = Color(0xFF4DE686), _forest = Color(0xFF175547), _soft = Color(0xFFEEFAF4);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PharmaMascot.precache();
  runApp(const DemoApp());
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Pharma Express',
        theme: ThemeData(fontFamily: 'Poppins', colorScheme: ColorScheme.fromSeed(seedColor: _forest)),
        home: const SearchScreen(),
      );
}

/// A waiting screen driven by the same timeline as the pose brief, ten times faster.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  MascotState _state = MascotState.values.asNameMap()[Uri.base.queryParameters['state']] ?? MascotState.idle;
  Timer? _timer;

  void _show(MascotState s) {
    _timer?.cancel();
    setState(() => _state = s);
  }

  void _simulate() {
    _timer?.cancel();
    final clock = Stopwatch()..start();
    setState(() => _state = MascotState.start);
    _timer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      final elapsed = clock.elapsed * 10;
      final next = mascotStateForSearch(elapsed: elapsed, extended: elapsed.inSeconds > 170, found: elapsed.inSeconds > 220);
      if (next != _state) setState(() => _state = next);
      if (next == MascotState.found) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(children: [
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: Container(
                      key: ValueKey(_state),
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 84),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(22)),
                      child: Text(_state.phrase, textAlign: TextAlign.center, style: const TextStyle(color: _ink, fontSize: 18, height: 1.35, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(child: Align(alignment: Alignment.bottomCenter, child: PharmaMascot(state: _state))),
                Container(
                  width: double.infinity,
                  color: _forest,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                    for (final s in MascotState.values)
                      ChoiceChip(label: Text(s.name), selected: s == _state, showCheckmark: false, selectedColor: _mint, backgroundColor: Colors.white, side: BorderSide.none, onSelected: (_) => _show(s)),
                    FilledButton(onPressed: _simulate, style: FilledButton.styleFrom(backgroundColor: _mint, foregroundColor: _ink), child: const Text('Simuler une recherche')),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}
