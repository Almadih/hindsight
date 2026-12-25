import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/models.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/review_logic.dart';
import 'package:hindsight/screens/review_moves.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/sfx.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Report report;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    report = Report.fromJson(jsonDecode(File('assets/demo/report.json').readAsStringSync()));
  });

  Future<T> withReview<T>(
    WidgetTester tester, {
    required int initialPly,
    required Future<PositionEval> Function(String fen) sidelineEval,
    required Future<T> Function() body,
  }) async {
    sfxEnabled = false;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final sem = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: ReviewMovesScreen(
            report: report,
            startFen: standardFen,
            initialPly: initialPly,
            sidelineEval: sidelineEval,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return await body();
    } finally {
      sem.dispose();
    }
  }

  Future<void> tapMove(WidgetTester tester, String from, String to) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^$from,')), warnIfMissed: false);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(RegExp('^$to,')), warnIfMissed: false);
    await tester.pump();
  }

  testWidgets('sideline inaccuracy shows best move arrow after feedback', (tester) async {
    final completers = <String, Completer<PositionEval>>{};
    await withReview(
      tester,
      initialPly: 0,
      sidelineEval: (fen) => completers.putIfAbsent(fen, Completer<PositionEval>.new).future,
      body: () async {
        await tapMove(tester, 'a2', 'a3');
        expect(find.textContaining('Thinking…'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Best move arrow')), findsNothing);

        final afterFen = positionOf(standardFen)!.play(dc.NormalMove.fromUci('a2a3')).fen;
        completers[standardFen]!.complete(
          PositionEval(standardFen, const [EngineLine(uci: 'e2e4', cp: 30, pv: ['e2e4'])]),
        );
        completers[afterFen]!.complete(
          PositionEval(afterFen, const [EngineLine(uci: 'e7e5', cp: 60, pv: ['e7e5'])]),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Best was e4'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Best move arrow from e2 to e4')), findsOneWidget);
      },
    );
  });

  testWidgets('sideline best move draws no best move arrow', (tester) async {
    const afterFen = 'rnbqkbnr/pppppppp/8/8/3P4/8/PPP1PPPP/RNBQKBNR b KQkq - 0 1';
    await withReview(
      tester,
      initialPly: 0,
      sidelineEval: (fen) async {
        if (fen == standardFen) {
          return PositionEval(fen, const [EngineLine(uci: 'd2d4', cp: 30, pv: ['d2d4'])]);
        }
        return PositionEval(afterFen, const [EngineLine(uci: 'd7d5', cp: -30, pv: ['d7d5'])]);
      },
      body: () async {
        await tapMove(tester, 'd2', 'd4');
        await tester.pumpAndSettle();

        expect(find.textContaining('d4 is best'), findsOneWidget);
        expect(find.textContaining('Best was'), findsNothing);
        expect(find.bySemanticsLabel(RegExp('Best move arrow')), findsNothing);
      },
    );
  });

  testWidgets('sideline branching before unsolved retryable error still shows best arrow on mobile', (tester) async {
    final err = report.moves.firstWhere(canRetry);
    final beforeFen = err.ply > 1 ? report.moves[err.ply - 2].fen : standardFen;
    final pos = positionOf(beforeFen)!;
    // Pick two legal moves distinct from the game's retryable error so the tap opens a sideline and gets a best arrow.
    final legal = [
      for (final entry in pos.legalMoves.entries)
        for (final dest in entry.value.squares)
          standardUci(pos, pos.normalizeMove(dc.NormalMove(from: entry.key, to: dest))),
    ].where((uci) => uci != err.uci && uci.length == 4).toList();
    final playedUci = legal[0];
    final bestUci = legal[1];
    final afterPos = pos.play(pos.normalizeMove(dc.NormalMove.fromUci(playedUci)));
    final afterFen = afterPos.fen;
    final oppEntry = afterPos.legalMoves.entries.firstWhere((e) => e.value.isNotEmpty);
    final oppReply = standardUci(
      afterPos,
      afterPos.normalizeMove(dc.NormalMove(from: oppEntry.key, to: oppEntry.value.squares.first)),
    );

    await withReview(
      tester,
      initialPly: err.ply - 1,
      sidelineEval: (fen) async {
        if (fen == beforeFen) {
          return PositionEval(fen, [EngineLine(uci: bestUci, cp: 200, pv: [bestUci])]);
        }
        // Make playedUci a clear mistake relative to bestUci regardless of side to move.
        return PositionEval(afterFen, [
          EngineLine(uci: oppReply, cp: 100, pv: [oppReply]),
        ]);
      },
      body: () async {
        await tapMove(tester, playedUci.substring(0, 2), playedUci.substring(2, 4));
        await tester.pumpAndSettle();

        expect(find.textContaining('Best was'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('Best move arrow from ${bestUci.substring(0, 2)} to ${bestUci.substring(2, 4)}')),
          findsOneWidget,
        );
      },
    );
  });

  testWidgets('retry shows every legal move, not the best one, and a second tap hides them', (tester) async {
    final err = report.moves.firstWhere(canRetry);
    final pos = positionOf(err.ply > 1 ? report.moves[err.ply - 2].fen : standardFen)!;
    final from = dc.Square.fromName(err.uci.substring(0, 2));
    Set<String> moves() => {
      for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
        if (s.properties.hint?.contains('possible move') ?? false) s.properties.label!.substring(0, 2),
    };
    await withReview(
      tester,
      initialPly: err.ply,
      sidelineEval: (fen) => Completer<PositionEval>().future,
      body: () async {
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        final piece = find.bySemanticsLabel(RegExp('^${from.name},'));
        await tester.tap(piece, warnIfMissed: false);
        await tester.pump();
        expect(moves(), {for (final to in dc.makeLegalMoves(pos, includeAlternateCastlingMoves: false)[from]!) to.name});
        expect(find.bySemanticsLabel(RegExp('Best move arrow')), findsNothing);
        await tester.tap(piece, warnIfMissed: false);
        await tester.pump();
        expect(moves(), isEmpty);
      },
    );
  });
}
