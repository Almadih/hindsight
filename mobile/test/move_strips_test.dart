import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/move_strips.dart';
import 'package:material_ui/material_ui.dart';

const _start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
const _sans = [
  'e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6', 'Ba4', 'Nf6',
  'O-O', 'Be7', 'Re1', 'b5', 'Bb3', 'd6', 'c3', 'O-O',
];

void main() {
  testWidgets('LineMoveStrip scrolls to current move, steps back, and resets at index 0', (t) async {
    t.view.physicalSize = const Size(320, 200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    Widget buildStrip(int index, {List<String> sans = _sans, bool disableAnimations = false}) => MediaQuery(
      data: MediaQueryData(size: const Size(320, 200), disableAnimations: disableAnimations),
      child: MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: LineMoveStrip(startFen: _start, sans: sans, index: index, onStep: (_) {}),
        ),
      ),
    );

    final scrollFinder = find.descendant(
      of: find.byType(LineMoveStrip),
      matching: find.byType(SingleChildScrollView),
    );
    ScrollPosition pos() => t.state<ScrollableState>(find.descendant(of: scrollFinder, matching: find.byType(Scrollable))).position;

    await t.pumpWidget(buildStrip(0));
    await t.pumpAndSettle();
    expect(pos().pixels, 0);

    // Jump deep into the line: last move should be scrolled into view.
    await t.pumpWidget(buildStrip(_sans.length));
    await t.pumpAndSettle();
    expect(pos().pixels, greaterThan(0));
    final stripRect = t.getRect(scrollFinder);
    final lastRect = t.getRect(find.text('O-O').last);
    expect(lastRect.left, greaterThanOrEqualTo(stripRect.left));
    expect(lastRect.right, lessThanOrEqualTo(stripRect.right));

    // Step back to index 1: first move is back in view and offset decreases.
    final farOffset = pos().pixels;
    await t.pumpWidget(buildStrip(1));
    await t.pumpAndSettle();
    expect(pos().pixels, lessThan(farOffset));
    final firstRect = t.getRect(find.text('1. e4'));
    expect(firstRect.left, greaterThanOrEqualTo(stripRect.left));
    expect(firstRect.right, lessThanOrEqualTo(stripRect.right));

    // Jump to end with disableAnimations: moves immediately without needing animation frames.
    await t.pumpWidget(buildStrip(_sans.length, disableAnimations: true));
    await t.pump();
    expect(pos().pixels, greaterThan(0));

    // Returning to index 0 scrolls back to start.
    await t.pumpWidget(buildStrip(0, disableAnimations: true));
    await t.pump();
    expect(pos().pixels, 0);
  });

  testWidgets('LineMoveStrip scrolls only the horizontal strip, not an outer vertical scrollable', (t) async {
    t.view.physicalSize = const Size(320, 400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final outer = ScrollController();
    addTearDown(outer.dispose);

    Widget build(int index) => MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          controller: outer,
          child: Column(
            children: [
              const SizedBox(height: 360),
              LineMoveStrip(startFen: _start, sans: _sans, index: index, onStep: (_) {}),
              const SizedBox(height: 360),
            ],
          ),
        ),
      ),
    );

    await t.pumpWidget(build(0));
    await t.pumpAndSettle();
    expect(outer.offset, 0);

    await t.pumpWidget(build(_sans.length));
    await t.pumpAndSettle();
    expect(outer.offset, 0);
  });
}
