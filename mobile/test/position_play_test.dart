import 'dart:async';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/models.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/review_logic.dart';
import 'package:hindsight/screens/position_play.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/board.dart';
import 'package:hindsight/widgets/sfx.dart';
import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:shared_preferences/shared_preferences.dart';

const promoFen = '7k/P7/8/8/8/8/8/K7 w - - 0 1';
const mateInOne = '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1';
const mated = 'R5k1/5ppp/8/8/8/8/8/6K1 b - - 1 1';
const stalemate = '7k/5Q2/6K1/8/8/8/8/8 b - - 0 1';

String after(String fen, String uci) => positionOf(fen)!.play(dc.NormalMove.fromUci(uci)).fen;

PositionEval line(String fen, String uci, [int cp = 0]) => PositionEval(fen, [EngineLine(uci: uci, cp: cp, pv: [uci])]);

/// Answers e2e4 (+0.3) at the start; elsewhere the first legal pawn or king move at +0.6 for the side to move.
Future<PositionEval> fakeEval(String fen) async {
  if (fen == standardFen) return line(fen, 'e2e4', 30);
  final pos = positionOf(fen)!;
  final e = pos.legalMoves.entries.firstWhere((e) => e.value.isNotEmpty);
  return line(fen, '${e.key.name}${e.value.first!.name}', 60);
}

final arrow = find.bySemanticsLabel(RegExp('Best move arrow'));
Finder arrowOf(String from, String to) => find.bySemanticsLabel(RegExp('Best move arrow from $from to $to'));
Finder square(String sq, [String piece = '']) => find.bySemanticsLabel(RegExp('^$sq, $piece'));
bool playBestOn(WidgetTester tester) =>
    tester.widget<InkWell>(find.ancestor(of: find.text('Play best'), matching: find.byType(InkWell))).onTap != null;

Future<void> open(
  WidgetTester tester,
  String fen,
  Future<PositionEval> Function(String fen) eval, {
  Size size = const Size(540, 1200),
}) async {
  sfxEnabled = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: appTheme(), home: PositionPlayScreen(fen: fen, eval: eval)));
  await tester.pumpAndSettle();
}

Future<void> tapMove(WidgetTester tester, String from, String to) async {
  await tester.tap(square(from), warnIfMissed: false);
  await tester.pump();
  await tester.tap(square(to), warnIfMissed: false);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Previous move'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  setUp(() async {
    await prefs.clear();
  });
  test('playSquares: standard castling UCI, promotion role, illegal moves', () {
    final castle = positionOf('4k3/8/8/8/8/8/8/4K2R w K - 0 1')!;
    expect(playSquares(castle, 'e1', 'g1')!.san, 'O-O');
    expect(playSquares(castle, 'e1', 'h1')!.uci, 'e1g1');
    final promo = positionOf(promoFen)!;
    expect(playSquares(promo, 'a7', 'a8')!.uci, 'a7a8q');
    expect(playSquares(promo, 'a7', 'a8', promotion: dc.Role.knight)!.san, 'a8=N');
    expect(playSquares(promo, 'a7', 'b8'), isNull);
  });

  testWidgets('verdict, "Best was", and an arrow for the current position that hides', (tester) async {
    final sem = tester.ensureSemantics();
    await open(tester, standardFen, fakeEval);
    expect(find.textContaining('White to move'), findsOneWidget);
    expect(arrowOf('e2', 'e4'), findsOneWidget);

    await tapMove(tester, 'a2', 'a3');
    expect(find.textContaining('a3 is'), findsOneWidget);
    expect(find.textContaining('Best was e4'), findsOneWidget);
    expect(arrowOf('e2', 'e4'), findsNothing);
    expect(arrow, findsOneWidget); // Black's best now

    await tapText(tester, 'Hide best');
    expect(arrow, findsNothing);
    expect(find.text('Best line hidden'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Best line:')), findsNothing);
    expect(find.textContaining('Best was e4'), findsOneWidget);
    await tapText(tester, 'Show best');
    expect(arrow, findsOneWidget);
    expect(find.text('Best line hidden'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'^Best line:')), findsOneWidget);
    sem.dispose();
  });

  testWidgets('Play best, stepping back, stepping forward and branching', (tester) async {
    final sem = tester.ensureSemantics();
    await open(tester, standardFen, fakeEval);
    await tapText(tester, 'Play best');
    expect(find.textContaining('e4 is best'), findsOneWidget);
    await tapText(tester, 'Play best');
    await back(tester);
    await back(tester);
    expect(find.textContaining('White to move'), findsOneWidget);

    await tapMove(tester, 'e2', 'e4'); // same move: the line is kept
    expect(tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_right), matching: find.byType(IconButton))).onPressed, isNotNull);

    await back(tester);
    await tapMove(tester, 'd2', 'd4');
    expect(find.textContaining('d4 is'), findsOneWidget);
    expect(tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_right), matching: find.byType(IconButton))).onPressed, isNull);
    sem.dispose();
  });

  testWidgets('underpromotion, a dismissed picker, and an illegal pawn drop', (tester) async {
    final sem = tester.ensureSemantics();
    await open(tester, promoFen, (fen) async => line(fen, fen == promoFen ? 'a7a8q' : 'h8g7'));
    await tapMove(tester, 'a7', 'b8');
    expect(find.text('Promote to'), findsNothing);

    await tapMove(tester, 'a7', 'a8');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(square('a7', 'white pawn'), findsOneWidget);

    await tapMove(tester, 'a7', 'a8');
    await tapText(tester, 'Knight');
    expect(square('a8', 'white knight'), findsOneWidget);
    sem.dispose();
  });

  testWidgets('a second tap on the selected piece deselects it', (tester) async {
    final sem = tester.ensureSemantics();
    await open(tester, promoFen, (fen) async => line(fen, 'a7a8q'));
    final hint = find.byWidgetPredicate((w) => w is Semantics && (w.properties.hint?.contains('possible move') ?? false));
    await tester.tap(square('a7'), warnIfMissed: false);
    await tester.pump();
    expect(hint, findsWidgets);
    await tester.tap(square('a7'), warnIfMissed: false);
    await tester.pump();
    expect(hint, findsNothing);
    sem.dispose();
  });

  testWidgets('Play best uses the engine promotion piece without asking', (tester) async {
    final sem = tester.ensureSemantics();
    await open(tester, promoFen, (fen) async => line(fen, fen == promoFen ? 'a7a8n' : 'h8g7'));
    await tapText(tester, 'Play best');
    expect(find.text('Promote to'), findsNothing);
    expect(square('a8', 'white knight'), findsOneWidget);
    sem.dispose();
  });

  testWidgets('finished positions: no arrow, no Play best, clear text', (tester) async {
    final sem = tester.ensureSemantics();
    for (final (fen, text) in [
      (mated, 'Checkmate. White wins.'),
      (stalemate, 'Stalemate'),
      ('7k/8/8/8/8/8/8/KN6 w - - 0 1', 'insufficient material'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      // Even an engine that returns a line (as the real one does for insufficient material) is ignored.
      await open(tester, fen, (fen) async => line(fen, 'b1c3'));
      expect(find.textContaining(text), findsOneWidget);
      expect(arrow, findsNothing);
      expect(playBestOn(tester), isFalse);
    }

    await tester.pumpWidget(const SizedBox());
    await open(tester, mateInOne, (fen) async => line(fen, 'a1a8'));
    await tapMove(tester, 'a1', 'a8');
    expect(find.textContaining('Checkmate. White wins.'), findsOneWidget);
    expect(find.text('Ra8# is best'), findsOneWidget);
    expect(arrow, findsNothing);
    expect(playBestOn(tester), isFalse);
    sem.dispose();
  });

  testWidgets('engine failure and empty lines say so, and returning retries', (tester) async {
    var calls = 0;
    await open(tester, standardFen, (fen) async {
      if (++calls == 1) throw StateError('boom');
      return PositionEval(fen, const []);
    });
    expect(find.textContaining('Engine unavailable'), findsNWidgets(2)); // bubble + best-line row
    expect(playBestOn(tester), isFalse);
    await tapMove(tester, 'e2', 'e4');
    expect(find.text('e4: engine unavailable'), findsOneWidget);
    final before = calls;
    await back(tester);
    expect(calls, greaterThan(before));
  });

  testWidgets('a dropped search is not a failure, is retried, and late results after dispose are ignored', (tester) async {
    final sem = tester.ensureSemantics();
    final asked = <(String, Completer<PositionEval>)>[];
    await open(tester, standardFen, (fen) {
      final c = Completer<PositionEval>();
      asked.add((fen, c));
      return c.future;
    });
    await tapMove(tester, 'e2', 'e4');
    expect(find.text('Judging e4…'), findsOneWidget);
    expect(find.text('Thinking…'), findsOneWidget); // only in best-line row, not repeated in bubble
    await tapMove(tester, 'e7', 'e5'); // the start position is now dropped
    asked.first.$2.completeError(StateError('analysis cancelled'));
    await tester.pumpAndSettle();
    expect(find.textContaining('unavailable'), findsNothing);
    await back(tester);
    await back(tester);
    expect(asked.where((a) => a.$1 == standardFen), hasLength(2));
    asked.lastWhere((a) => a.$1 == standardFen).$2.complete(line(standardFen, 'e2e4'));
    await tester.pumpAndSettle();
    expect(arrowOf('e2', 'e4'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    for (final (fen, c) in asked) {
      if (!c.isCompleted) c.complete(line(fen, 'a2a3'));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    sem.dispose();
  });

  testWidgets('no overflow and a steady board on small, wide and tablet screens', (tester) async {
    final sem = tester.ensureSemantics();
    for (final size in const [
      Size(320, 568),
      Size(360, 640),
      Size(376, 830),
      Size(412, 915),
      Size(640, 360),
      Size(800, 1280),
      Size(1280, 800),
    ]) {
      await tester.pumpWidget(const SizedBox());
      final pending = Completer<PositionEval>();
      final first = after(standardFen, 'a2a3');
      await open(tester, standardFen, (fen) => fen == first ? pending.future : fakeEval(fen), size: size);
      await tapMove(tester, 'a2', 'a3');
      final board = tester.getRect(find.byType(ChessBoard));
      pending.complete(line(first, 'e7e5', 90));
      await tester.pumpAndSettle();
      expect(find.textContaining('Best was e4'), findsOneWidget);
      expect(tester.getRect(find.byType(ChessBoard)), board, reason: '$size');
      expect(tester.takeException(), isNull, reason: '$size');
    }
    sem.dispose();
  });

  testWidgets('best line shows numbered moves for White and Black to move, and hides cleanly', (tester) async {
    final sem = tester.ensureSemantics();
    const puzzleFen = 'r2qkb1r/pp2nppp/3p4/2pNN1B1/2BnP3/3P4/PPP2PPP/R2bK2R w KQkq - 0 1';
    const blackFen = 'r2qkb1r/pp2nppp/3p1N2/2p1N1B1/2BnP3/3P4/PPP2PPP/R2bK2R b KQkq - 1 1';
    await open(
      tester,
      puzzleFen,
      (fen) async => PositionEval(fen, [
        if (fen == puzzleFen)
          const EngineLine(uci: 'd5f6', mate: 2, pv: ['d5f6', 'g7f6', 'c4f7'])
        else
          const EngineLine(uci: 'g7f6', mate: -1, pv: ['g7f6', 'c4f7']),
      ]),
      size: const Size(376, 830),
    );
    expect(find.text('1. Nf6+ gxf6 2. Bxf7#'), findsOneWidget);
    expect(find.text('M2'), findsNWidgets(2)); // eval bar + best-line chip
    expect(find.bySemanticsLabel('Best line: M2 1. Nf6+ gxf6 2. Bxf7#'), findsOneWidget);
    expect(find.text('Your moves appear here'), findsOneWidget);

    await tapText(tester, 'Hide best');
    expect(arrow, findsNothing);
    expect(find.text('Best line hidden'), findsOneWidget);
    expect(find.text('1. Nf6+ gxf6 2. Bxf7#'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Nf6|Bxf7')), findsNothing);
    await tapText(tester, 'Show best');
    expect(find.text('1. Nf6+ gxf6 2. Bxf7#'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      blackFen,
      (fen) async => PositionEval(fen, const [EngineLine(uci: 'g7f6', mate: -1, pv: ['g7f6', 'c4f7'])]),
      size: const Size(376, 830),
    );
    expect(find.text('1... gxf6 2. Bxf7#'), findsOneWidget);
    expect(find.bySemanticsLabel('Best line: M1 1... gxf6 2. Bxf7#'), findsOneWidget);
    sem.dispose();
  });

  testWidgets('board position stays fixed across thinking, verdict and mate', (tester) async {
    final pending = Completer<PositionEval>();
    await open(
      tester,
      mateInOne,
      (fen) => fen == mateInOne ? pending.future : Future.value(PositionEval(fen, const [])),
      size: const Size(376, 830),
    );
    final thinkingBoard = tester.getRect(find.byType(ChessBoard));
    pending.complete(line(mateInOne, 'a1a8', 900));
    await tester.pumpAndSettle();
    final verdictBoard = tester.getRect(find.byType(ChessBoard));
    expect(verdictBoard, thinkingBoard);

    await tapMove(tester, 'a1', 'a8');
    final mateBoard = tester.getRect(find.byType(ChessBoard));
    expect(mateBoard, thinkingBoard);
    expect(find.textContaining('Checkmate. White wins.'), findsWidgets);
  });

  testWidgets('Black to move puts Black at the bottom', (tester) async {
    await open(tester, after(standardFen, 'e2e4'), fakeEval);
    expect(tester.widget<ChessBoard>(find.byType(ChessBoard)).flipped, isTrue);
  });

  testWidgets('starting position shows Thinking… only while searching', (tester) async {
    final pending = Completer<PositionEval>();
    await open(tester, standardFen, (_) => pending.future);
    expect(find.textContaining('Thinking…'), findsOneWidget);
    pending.complete(line(standardFen, 'e2e4', 30));
    await tester.pumpAndSettle();
    expect(find.textContaining('Thinking…'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await open(tester, mated, (_) => Completer<PositionEval>().future);
    expect(find.textContaining('Thinking…'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await open(tester, standardFen, (_) => Future<PositionEval>.error(StateError('boom')));
    expect(find.textContaining('Thinking…'), findsNothing);
    expect(find.textContaining('Engine unavailable'), findsNWidgets(2));
  });

  testWidgets('a failed start position says so even with the best line hidden', (tester) async {
    final pending = Completer<PositionEval>();
    await open(tester, standardFen, (_) => pending.future);
    await tapText(tester, 'Hide best');
    pending.completeError(StateError('boom'));
    await tester.pumpAndSettle();
    expect(find.text('Engine unavailable'), findsOneWidget);
    expect(find.text('White to move. Engine unavailable.'), findsOneWidget);
    expect(find.text('Best line hidden'), findsNothing);
  });

  testWidgets('large text: nothing clips or overflows at 640x360 with system bars', (tester) async {
    final sem = tester.ensureSemantics();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    await open(tester, standardFen, fakeEval, size: const Size(640, 360));
    expect(tester.takeException(), isNull);
    await tapMove(tester, 'a2', 'a3');
    expect(tester.takeException(), isNull);
    // The eval chip is scaled into the bar instead of being squeezed.
    final chip = tester.renderObject<RenderBox>(
      find.descendant(
        of: find.ancestor(of: find.textContaining('1... '), matching: find.byType(Row)).first,
        matching: find.textContaining('0.6'),
      ),
    );
    expect(chip.size.height, greaterThanOrEqualTo(chip.getMaxIntrinsicHeight(chip.size.width)));
    sem.dispose();
  });

  testWidgets('no overflow on play screen at 320x568 with large text scale', (tester) async {
    final sem = tester.ensureSemantics();
    for (final scale in const [1.6, 2.0]) {
      await tester.pumpWidget(const SizedBox());
      sfxEnabled = false;
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: const Size(320, 568), textScaler: TextScaler.linear(scale)),
          child: MaterialApp(theme: appTheme(), home: const PositionPlayScreen(fen: standardFen, eval: fakeEval)),
        ),
      );
      await tester.pumpAndSettle();
      await tapMove(tester, 'a2', 'a3');
      expect(find.textContaining('Best was e4'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'scale=$scale');
    }
    sem.dispose();
  });

  test('positionAnalysisDepth follows qualityDepth setting', () {
    expect(positionAnalysisDepth(), qualityDepth['quick']);
    quality = 'standard';
    expect(positionAnalysisDepth(), qualityDepth['standard']);
    quality = 'deep';
    expect(positionAnalysisDepth(), qualityDepth['deep']);
  });

  testWidgets('Copy FEN menu action copies current FEN and shows feedback', (tester) async {
    String? copied;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await open(tester, standardFen, fakeEval);
    await tapMove(tester, 'e2', 'e4');
    await tester.tap(find.byTooltip('Position options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy FEN'));
    await tester.pumpAndSettle();

    expect(copied, after(standardFen, 'e2e4'));
    expect(find.text('FEN copied'), findsOneWidget);
  });
}
