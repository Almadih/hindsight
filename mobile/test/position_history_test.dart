import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/models.dart';
import 'package:hindsight/position_history.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/review_logic.dart';
import 'package:hindsight/screens/position_history.dart';
import 'package:hindsight/screens/position_play.dart';
import 'package:hindsight/screens/position_setup.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/green_button.dart';
import 'package:hindsight/widgets/sfx.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _fenBlack = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';
const _fenEndgame = '8/5pk1/6p1/8/8/6P1/5PK1/4R3 w - - 0 1';

Future<PositionEval> _fakeEval(String fen) async {
  final pos = positionOf(fen)!;
  final e = pos.legalMoves.entries.firstWhere((e) => e.value.isNotEmpty);
  return PositionEval(fen, [EngineLine(uci: '${e.key.name}${e.value.first!.name}', cp: 30, pv: const [])]);
}

Finder _square(String sq) => find.bySemanticsLabel(RegExp('^$sq, '));

Future<void> _tapMove(WidgetTester tester, String from, String to) async {
  await tester.tap(_square(from), warnIfMissed: false);
  await tester.pump();
  await tester.tap(_square(to), warnIfMissed: false);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  setUp(() async {
    sfxEnabled = false;
    await prefs.clear();
  });

  group('storage rules', () {
    test('prefix dedupe and same start with different line kept', () {
      final first = savePosition(standardFen, ['e2e4'], time: 100);
      expect(first, ['e2e4']);
      expect(loadPositions(), hasLength(1));

      // Longer continuation drops the prefix.
      savePosition(standardFen, ['e2e4', 'e7e5'], time: 200);
      var list = loadPositions();
      expect(list, hasLength(1));
      expect(list.first.moves, ['e2e4', 'e7e5']);

      // Re-saving a prefix or equal entry: equal drops old, different line stays.
      savePosition(standardFen, ['d2d4'], time: 300);
      list = loadPositions();
      expect(list, hasLength(2));
      expect(list[0].moves, ['d2d4']);
      expect(list[1].moves, ['e2e4', 'e7e5']);

      // Saving a full line with an existing prefix removes that prefix only.
      savePosition(standardFen, ['d2d4', 'd7d5'], time: 400);
      list = loadPositions();
      expect(list, hasLength(2));
      expect(list[0].moves, ['d2d4', 'd7d5']);
      expect(list[1].moves, ['e2e4', 'e7e5']);
    });

    test('reopening a stored start without moves does not wipe or duplicate', () {
      savePosition(standardFen, ['e2e4', 'e7e5'], time: 100);
      savePosition(_fenEndgame, ['e1e7'], time: 200);

      // Opening standardFen with no moves bumps its existing entry to the top.
      final res = savePosition(standardFen, const [], time: 300);
      expect(res, isNull);
      final list = loadPositions();
      expect(list, hasLength(2));
      expect(list[0].fen, standardFen);
      expect(list[0].moves, ['e2e4', 'e7e5']);
      expect(list[0].time, 300);
      expect(list[1].fen, _fenEndgame);
    });

    test('branch replaces in the same session using replaces parameter', () {
      final s1 = savePosition(standardFen, ['e2e4', 'e7e5'], time: 100);
      final s2 = savePosition(standardFen, ['d2d4'], replaces: s1, time: 200);
      expect(s2, ['d2d4']);
      final list = loadPositions();
      expect(list, hasLength(1));
      expect(list.first.moves, ['d2d4']);
    });

    test('cap of 100 entries keeps newest', () {
      for (var i = 0; i < 110; i++) {
        // 110 distinct valid king+pawn positions along rank 2..6.
        final file = i % 8;
        final rank = 2 + (i ~/ 8) % 5;
        final emptyBefore = file == 0 ? '' : '$file';
        final emptyAfter = 7 - file == 0 ? '' : '${7 - file}';
        final pawnRow = '${emptyBefore}P$emptyAfter';
        final rows = List.generate(8, (r) {
          final rankNum = 8 - r;
          if (rankNum == 8) return '4k3';
          if (rankNum == 1) return '4K3';
          if (rankNum == rank) return pawnRow;
          return '8';
        });
        // Add a rook on a unique square when needed to keep >64 distinct FENs.
        final extra = i >= 40 ? 'R' : '';
        if (extra.isNotEmpty) {
          final rookFile = (i - 40) % 8;
          final rookRowIdx = 1 + ((i - 40) ~/ 8) % 3;
          final row = rows[rookRowIdx] == '8' ? rookRowIdx : (rookRowIdx + 1).clamp(1, 6);
          if (rows[row] == '8') {
            final eb = rookFile == 0 ? '' : '$rookFile';
            final ea = 7 - rookFile == 0 ? '' : '${7 - rookFile}';
            rows[row] = '${eb}R$ea';
          }
        }
        savePosition('${rows.join('/')} w - - 0 1', const [], time: i);
      }
      final list = loadPositions();
      expect(list, hasLength(maxPositionHistory));
      expect(list.first.time, 109);
    });

    test('corrupt and illegal entries skipped; illegal moves cut the line', () async {
      final good = jsonEncode({'fen': standardFen, 'moves': ['e2e4', 'e7e5'], 'time': 50});
      final truncated = jsonEncode({'fen': standardFen, 'moves': ['d2d4', 'z9z9', 'd7d5'], 'time': 40});
      final illegalFen = jsonEncode({'fen': '8/8/8/8/8/8/8/8 w - - 0 1', 'moves': [], 'time': 30});
      final badTypes = jsonEncode({'fen': standardFen, 'moves': 'e2e4', 'time': 'now'});
      await prefs.setStringList(positionsKey, [
        'not json{{{',
        illegalFen,
        badTypes,
        good,
        truncated,
        '{}',
      ]);

      final list = loadPositions();
      expect(list, hasLength(2));
      expect(list[0].moves, ['e2e4', 'e7e5']);
      expect(list[1].moves, ['d2d4']);
      expect(list[1].sans, ['d4']);
    });

    test('formatPositionDate covers Today, Yesterday, this year, and other year', () {
      final now = DateTime(2026, 12, 25, 16, 30);
      expect(formatPositionDate(DateTime(2026, 12, 25, 14, 5).millisecondsSinceEpoch, now: now), 'Today 14:05');
      expect(formatPositionDate(DateTime(2026, 12, 24, 23, 59).millisecondsSinceEpoch, now: now), 'Yesterday');
      expect(formatPositionDate(DateTime(2026, 11, 8, 9, 0).millisecondsSinceEpoch, now: now), '8 Nov');
      expect(formatPositionDate(DateTime(2025, 12, 25, 12, 0).millisecondsSinceEpoch, now: now), '25 Dec 2025');
    });
  });

  group('stored lines are kept', () {
    List<List<String>> lines() => [for (final e in loadPositions()) e.moves];

    test('a line that another entry holds is bumped, not overwritten', () {
      savePosition(standardFen, ['d2d4', 'd7d5'], time: 100);
      var own = savePosition(standardFen, const [], time: 200);
      own = savePosition(standardFen, ['e2e4'], replaces: own, time: 300);
      own = savePosition(standardFen, ['d2d4'], replaces: own, time: 400);
      expect(own, isNull);
      own = savePosition(standardFen, ['d2d4', 'd7d5'], replaces: own, time: 500);
      savePosition(standardFen, ['c2c4'], replaces: own, time: 600);
      expect(lines(), [['c2c4'], ['d2d4', 'd7d5']]);
    });

    test('an undecodable entry survives next to saves, deletes and Undo', () async {
      await prefs.setStringList(positionsKey, ['not json{{{']);
      final own = savePosition(standardFen, ['e2e4'], time: 100);
      savePosition(standardFen, ['d2d4'], replaces: own, time: 200);
      final entry = loadPositions().single;
      deletePosition(entry);
      restorePosition(entry);
      expect(prefs.getStringList(positionsKey), contains('not json{{{'));
      expect(lines(), [['d2d4']]);
    });

    test('Undo keeps newest first after other changes', () {
      savePosition(standardFen, ['e2e4'], time: 100);
      savePosition(_fenBlack, const [], time: 200);
      savePosition(_fenEndgame, const [], time: 300);
      final middle = loadPositions()[1];
      deletePosition(middle);
      savePosition(standardFen, ['d2d4'], time: 400);
      restorePosition(middle);
      expect([for (final e in loadPositions()) e.time], [400, 300, 200, 100]);
    });

    test('dates compare calendar days across a clock change', () {
      // Meaningful with TZ=America/New_York, where 8 March 2026 has 23 hours.
      final then = DateTime(2026, 3, 8, 12).millisecondsSinceEpoch;
      expect(formatPositionDate(then, now: DateTime(2026, 3, 9, 12)), 'Yesterday');
    });
  });

  group('bad stored data', () {
    test('an out-of-range time skips only that entry', () async {
      await prefs.setStringList(positionsKey, [
        jsonEncode({'fen': standardFen, 'moves': [], 'time': 9000000000000000}),
        jsonEncode({'fen': _fenEndgame, 'moves': [], 'time': 1}),
      ]);
      expect(loadPositions().single.fen, _fenEndgame);
    });

    testWidgets('a non-list value does not stop either screen from opening', (tester) async {
      await prefs.setString(positionsKey, 'oops');
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      expect(find.text('No positions yet'), findsOneWidget);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionPlayScreen(fen: standardFen, eval: _fakeEval)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(loadPositions(), hasLength(1));
    });
  });

  group('PositionPlayScreen persistence', () {
    testWidgets('replaying part of a stored line leaves it alone', (tester) async {
      final sem = tester.ensureSemantics();
      savePosition(standardFen, ['d2d4', 'd7d5'], time: 100);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionPlayScreen(fen: standardFen, eval: _fakeEval)));
      await tester.pumpAndSettle();
      await _tapMove(tester, 'd2', 'd4');
      expect([for (final e in loadPositions()) e.moves], [['d2d4', 'd7d5']]);
      await tester.tap(find.byTooltip('Previous move'));
      await tester.pumpAndSettle();
      await _tapMove(tester, 'c2', 'c4');
      expect([for (final e in loadPositions()) e.moves], [['c2c4'], ['d2d4', 'd7d5']]);
      sem.dispose();
    });

    testWidgets('saves on open and after each move; simulated restart restores line', (tester) async {
      final sem = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionPlayScreen(fen: standardFen, eval: _fakeEval)));
      await tester.pumpAndSettle();
      expect(loadPositions(), hasLength(1));
      expect(loadPositions().first.moves, isEmpty);

      await _tapMove(tester, 'e2', 'e4');
      expect(loadPositions().first.moves, ['e2e4']);

      await _tapMove(tester, 'e7', 'e5');
      expect(loadPositions().first.moves, ['e2e4', 'e7e5']);

      // Simulate stepping back: stored line must NOT shorten.
      await tester.tap(find.byTooltip('Previous move'));
      await tester.pumpAndSettle();
      expect(loadPositions().first.moves, ['e2e4', 'e7e5']);

      // Branching in the same session replaces the entry.
      await _tapMove(tester, 'c7', 'c5');
      final raw = prefs.getStringList(positionsKey)!;
      expect(raw, hasLength(1));
      final restored = parseSavedPosition(raw.first)!;
      expect(restored.moves, ['e2e4', 'c7c5']);
      expect(restored.sans, ['e4', 'c5']);
      sem.dispose();
    });

    testWidgets('resume opens on last move and continues the same entry', (tester) async {
      final sem = tester.ensureSemantics();
      savePosition(standardFen, ['e2e4', 'e7e5'], time: 100);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: const PositionPlayScreen(fen: standardFen, initialMoves: ['e2e4', 'e7e5'], eval: _fakeEval),
        ),
      );
      await tester.pumpAndSettle();

      // Opens on last move: Next is disabled, Previous is enabled.
      expect(
        tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_right), matching: find.byType(IconButton))).onPressed,
        isNull,
      );
      expect(
        tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_left), matching: find.byType(IconButton))).onPressed,
        isNotNull,
      );

      // Step back to move 1 and branch: continues and replaces the same entry.
      await tester.tap(find.byTooltip('Previous move'));
      await tester.pumpAndSettle();
      await _tapMove(tester, 'd7', 'd5');
      final list = loadPositions();
      expect(list, hasLength(1));
      expect(list.first.moves, ['e2e4', 'd7d5']);
      sem.dispose();
    });
  });

  group('PositionHistoryScreen UI', () {
    testWidgets('empty state hides Clear all', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();
      expect(find.text('No positions yet'), findsOneWidget);
      expect(find.text('Positions you analyze are saved here on your phone.'), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);
    });

    testWidgets('History button sits left of Flip board in PositionSetupScreen', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionSetupScreen()));
      await tester.pumpAndSettle();
      final history = find.byTooltip('History');
      final flip = find.byTooltip('Flip board');
      expect(history, findsOneWidget);
      expect(flip, findsOneWidget);
      expect(tester.getCenter(history).dx, lessThan(tester.getCenter(flip).dx));
    });

    testWidgets('delete with Undo restores at its old index', (tester) async {
      savePosition(standardFen, ['e2e4', 'e7e5'], time: 100);
      savePosition(_fenBlack, ['e7e5'], time: 200);
      savePosition(_fenEndgame, ['e1e7'], time: 300);

      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();

      // Swipe delete the middle entry.
      await tester.drag(find.textContaining('1... e5'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text('Position deleted'), findsOneWidget);
      expect(loadPositions(), hasLength(2));
      expect(loadPositions().any((e) => e.fen == _fenBlack), isFalse);

      // Undo restores it back at index 1.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final list = loadPositions();
      expect(list, hasLength(3));
      expect(list[1].fen, _fenBlack);
    });

    Future<void> deleteRow(WidgetTester tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      savePosition(_fenEndgame, const [], time: 200);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen(eval: _fakeEval)));
      await tester.pumpAndSettle();
      await tester.drag(find.textContaining('1. e4'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
    }

    testWidgets('Undo expires', (tester) async {
      await deleteRow(tester);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('opening a row removes Undo', (tester) async {
      await deleteRow(tester);
      await tester.tap(find.text('No moves played'));
      await tester.pumpAndSettle();
      expect(find.byType(PositionPlayScreen), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('leaving the screen removes Undo', (tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionSetupScreen()));
      await tester.tap(find.byTooltip('History'));
      await tester.pumpAndSettle();
      await tester.drag(find.textContaining('1. e4'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('swiping a row away and opening another before resize ends does not show Undo', (tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      savePosition(_fenEndgame, const [], time: 200);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen(eval: _fakeEval)));
      await tester.pumpAndSettle();

      await tester.drag(find.textContaining('1. e4'), const Offset(-400, 0));
      await tester.pump();
      await tester.tap(find.text('No moves played'));
      await tester.pumpAndSettle();
      expect(find.byType(PositionPlayScreen), findsOneWidget);
      expect(loadPositions().any((e) => e.fen == standardFen), isFalse);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('deleting two rows and leaving quickly does not show queued Undo', (tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      savePosition(_fenBlack, ['e7e5'], time: 200);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionSetupScreen()));
      await tester.tap(find.byTooltip('History'));
      await tester.pumpAndSettle();

      // Delete row 1 so its SnackBar is showing.
      await tester.drag(find.textContaining('1. e4'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);

      // Delete row 2 (queues a second SnackBar behind the first's exit animation).
      await tester.drag(find.textContaining('1... e5'), const Offset(-400, 0));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 50));

      // Leave before the first SnackBar finishes hiding.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(PositionSetupScreen), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('deleting from item menu still shows Undo', (tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();

      await tester.longPress(find.textContaining('1. e4'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(loadPositions(), isEmpty);
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('Clear all removes Undo', (tester) async {
      await deleteRow(tester);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Clear all').last);
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
      expect(loadPositions(), isEmpty);
    });

    testWidgets('rows describe the final position', (tester) async {
      savePosition(standardFen, ['f2f3', 'e7e5', 'g2g4', 'd8h4'], time: 100);
      savePosition('7k/8/6K1/8/8/8/8/5Q2 w - - 0 1', ['f1f7'], time: 200);
      savePosition('4k3/8/8/8/8/8/3p4/4K3 w - - 0 1', ['e1d2'], time: 300);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();
      for (final label in ['Checkmate', 'Stalemate', 'Draw']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('large text is scaled down, not cut or broken', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: SizedBox(width: 120, child: GreenButton('Play best', onPressed: () {}))),
      ));
      void laidOutInFull(String label) {
        final box = tester.renderObject<RenderBox>(find.text(label));
        expect(box.size.width, greaterThan(box.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: label);
      }

      laidOutInFull('Play best');
      expect(tester.getRect(find.text('Play best')).width, lessThanOrEqualTo(120));

      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionSetupScreen()));
      await tester.pumpAndSettle();
      for (final label in ['Erase', 'Paste FEN', 'White to move']) {
        laidOutInFull(label);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen reader gets one row label and custom Delete action', (tester) async {
      final sem = tester.ensureSemantics();
      savePosition(standardFen, ['e2e4'], time: DateTime.now().millisecondsSinceEpoch);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();

      final rowNode = find.bySemanticsLabel(RegExp(r'^Black to move\. 1\. e4\.'));
      expect(rowNode, findsOneWidget);
      final data = tester.getSemantics(rowNode).getSemanticsData();
      expect(data.customSemanticsActionIds, isNotEmpty);
      expect(find.bySemanticsLabel(RegExp('^e4, white pawn')), findsNothing);
      sem.dispose();
    });

    testWidgets('Clear all confirms with dialog and empties the list', (tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(find.text('Clear position history?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(loadPositions(), hasLength(1));

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Clear all').last);
      await tester.pumpAndSettle();
      expect(loadPositions(), isEmpty);
      expect(find.text('No positions yet'), findsOneWidget);
    });

    testWidgets('no overflow across phone, landscape, tablet and text scale 2.0', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      savePosition(standardFen, ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6', 'b5a4', 'g8f6', 'e1g1'], time: now);
      savePosition(_fenBlack, ['e7e5', 'g1f3'], time: now - 86400000);
      savePosition(_fenEndgame, const [], time: now - 86400000 * 10);

      for (final size in const [
        Size(320, 568),
        Size(376, 830),
        Size(640, 360),
        Size(800, 1280),
      ]) {
        for (final scale in const [1.0, 2.0]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
              child: MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'size=$size scale=$scale');
        }
      }
    });

    testWidgets('search field narrows items by move, label, or FEN and clears cleanly', (tester) async {
      savePosition(standardFen, ['e2e4'], time: 100);
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing); // hidden when only 1 item

      savePosition(_fenEndgame, ['e1e7'], time: 200);
      savePosition(standardFen, ['f2f3', 'e7e5', 'g2g4', 'd8h4'], time: 300);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionHistoryScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Re7');
      await tester.pumpAndSettle();
      expect(find.textContaining('1. Re7'), findsOneWidget);
      expect(find.textContaining('1. e4'), findsNothing);
      expect(find.text('Checkmate'), findsNothing);

      await tester.enterText(find.byType(TextField), 'checkmate');
      await tester.pumpAndSettle();
      expect(find.text('Checkmate'), findsOneWidget);
      expect(find.textContaining('1. Re7'), findsNothing);

      await tester.enterText(find.byType(TextField), '4R3');
      await tester.pumpAndSettle();
      expect(find.textContaining('1. Re7'), findsOneWidget);
      expect(find.text('Checkmate'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nonexistent-xyz');
      await tester.pumpAndSettle();
      expect(find.text('No matching positions'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear filter'));
      await tester.pumpAndSettle();
      expect(find.text('Checkmate'), findsOneWidget);
      expect(find.textContaining('1. Re7'), findsOneWidget);
      expect(find.textContaining('1. e4'), findsOneWidget);
    });
  });
}
