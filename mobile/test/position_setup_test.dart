import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hindsight/position_setup.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/screens/home.dart';
import 'package:hindsight/screens/position_play.dart';
import 'package:hindsight/screens/position_setup.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/board.dart';
import 'package:hindsight/widgets/green_button.dart';

const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  test('normalises board-only and partial FENs', () {
    expect(positionFen('  4k3/8/8/8/8/8/8/4K3 \n').fen, '4k3/8/8/8/8/8/8/4K3 w - - 0 1');
    expect(positionFen('4k3/8/8/8/8/8/8/4K3 b').fen, '4k3/8/8/8/8/8/8/4K3 b - - 0 1');
    // Checkmate is a valid position.
    expect(positionFen('rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3').error, isNull);
    // Castling rights that need an off-home king or rook are dropped.
    expect(positionFen('4k3/8/8/8/8/8/8/3K3R w K').fen, '4k3/8/8/8/8/8/8/3K3R w - - 0 1');
    // Halfmove clock is always reset to 0 while keeping the move number.
    expect(positionFen('4k3/8/8/8/8/8/8/3QK3 b - - 150 9999').fen, '4k3/8/8/8/8/8/8/3QK3 b - - 0 9999');
    expect(
      positionFen('rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3').fen,
      'rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 0 3',
    );
  });

  test('explains what is wrong', () {
    String? why(String fen) => positionFen(fen).error;
    const junk = 'That isn\'t a readable chess FEN.';
    for (final fen in [
      'hello', '8/8', '4k3/8/8/8/8/8/8/4K3 x', '4k3/8/8/8/8/8/8/-K6', '4k3/8/8/8/8/8/8/4K3[Q] w',
      '4k3/8/8/8/8/8/8/4K3/Q w', '4k3/8/8/8/8/8/8/3QK~3 w', '4k3/8/8/8/8/8/8/4K3 w - - 3+3 0 1',
    ]) {
      expect(why(fen), junk, reason: fen);
    }
    expect(why(''), junk);
    expect(why('8/8/8/8/8/8/8/8'), 'The board is empty.');
    expect(why('8/8/8/8/8/8/8/4K3'), 'Black needs a king.');
    expect(why('4k3/8/8/8/8/8/8/3KK3'), 'White has more than one king.');
    expect(why('4k3/8/8/8/8/8/8/4RK2 w'), 'Black is in check, so it must be their turn.');
    expect(why('4k3/8/8/8/8/8/8/P3K3'), 'Pawns can\'t stand on the first or last rank.');
    expect(why('4k3/8/8/8/8/P7/PPPPPPPP/4K3'), 'White has more than 8 pawns.');
    expect(why('4k3/8/8/8/8/NNNNNNNN/NNNNNNNN/4K3'), 'White has more than 16 pieces.');
    expect(why('4k3/8/8/8/8/8/PPPPPPPP/QQ2K3'), 'White has too many promoted pieces for its pawns.');
    expect(why('4k3/8/8/8/8/8/PPPPPPP1/QQ2K3'), isNull);
    expect(why('4k3/8/8/8/1b6/8/8/r3K3 w'), isNull); // a double check that can happen
    expect(why('4k3/8/8/8/8/8/4r3/r3K2r w'), 'That check could not happen in a real game.');
  });

  Future<void> open(WidgetTester t, {Widget home = const PositionSetupScreen(), Size size = const Size(400, 1400)}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: appTheme(), home: home));
  }

  String field(WidgetTester t) => t.widget<TextField>(find.byType(TextField)).controller!.text;
  String board(WidgetTester t) => t.widget<ChessBoard>(find.byType(ChessBoard)).fen;
  bool canAnalyze(WidgetTester t) => t.widget<GreenButton>(find.byType(GreenButton)).onPressed != null;
  FilterChip chip(WidgetTester t, String label) => t.widget<FilterChip>(find.widgetWithText(FilterChip, label));

  Future<void> enter(WidgetTester t, String fen) async {
    await t.enterText(find.byType(TextField), fen);
    await t.pump();
  }

  Future<void> tapSquare(WidgetTester t, String square) async {
    final b = find.byType(ChessBoard);
    final s = t.getSize(b).width / 8;
    await t.tapAt(t.getTopLeft(b) + Offset((square.codeUnitAt(0) - 97 + .5) * s, (8.5 - int.parse(square[1])) * s));
    await t.pump();
  }

  Future<void> pick(WidgetTester t, String label) async {
    await t.tap(find.bySemanticsLabel(label));
    await t.pump();
  }

  testWidgets('places and erases pieces', (t) async {
    final h = t.ensureSemantics();
    await open(t);
    await t.tap(find.text('Clear'));
    await t.pump();
    await pick(t, 'White king');
    await tapSquare(t, 'e1');
    await pick(t, 'Black king');
    await tapSquare(t, 'e8');
    expect(field(t), '4k3/8/8/8/8/8/8/4K3 w - - 0 1');
    expect(t.getSemantics(find.bySemanticsLabel('Black king')).flagsCollection.isSelected.toString(), contains('isTrue'));
    await tapSquare(t, 'e8'); // same piece again clears it
    expect(field(t), '8/8/8/8/8/8/8/4K3 w - - 0 1');
    await pick(t, 'Eraser');
    await tapSquare(t, 'e1');
    expect(field(t), '8/8/8/8/8/8/8/8 w - - 0 1');
    h.dispose();
  });

  testWidgets('FEN field and board stay in sync', (t) async {
    await open(t);
    expect(field(t), start);
    const ep = 'rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR w KQkq f6 0 3';
    await enter(t, ep);
    expect(board(t), ep);
    await enter(t, 'junk');
    expect(board(t), ep);
    expect(canAnalyze(t), false);
    expect(find.text('That isn\'t a readable chess FEN.'), findsOneWidget);
    await enter(t, ep);
    // Editing the board drops en passant and overwrites the field.
    await t.tap(find.text('Black to move'));
    await t.pump();
    expect(field(t), 'rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1');
  });

  testWidgets('castling toggles follow king and rook', (t) async {
    final h = t.ensureSemantics();
    await open(t);
    expect(chip(t, 'White O-O').selected, true);
    await pick(t, 'Eraser');
    await tapSquare(t, 'h1');
    expect(chip(t, 'White O-O').onSelected, isNull);
    expect(chip(t, 'White O-O').selected, false);
    expect(chip(t, 'White O-O-O').selected, true);
    await pick(t, 'White rook');
    await tapSquare(t, 'h1'); // the right stays off until asked for
    expect(chip(t, 'White O-O').onSelected, isNotNull);
    expect(chip(t, 'White O-O').selected, false);
    await t.tap(find.text('White O-O'));
    await t.pump();
    expect(field(t), start);
    h.dispose();
  });

  testWidgets('Analyze is disabled with an error, then passes the normalised FEN', (t) async {
    await open(t);
    await enter(t, '8/8/8/8/8/8/8/4K3');
    expect(canAnalyze(t), false);
    expect(find.text('Black needs a king.'), findsOneWidget);
    await enter(t, ' 4k3/8/8/8/8/8/8/4K3 ');
    await t.tap(find.text('Analyze'));
    await t.pumpAndSettle();
    expect(t.widget<PositionPlayScreen>(find.byType(PositionPlayScreen)).fen, '4k3/8/8/8/8/8/8/4K3 w - - 0 1');
  });

  testWidgets('Paste replaces the text and updates the board; empty clipboard changes nothing', (t) async {
    const pasted = '4k3/8/8/8/8/8/8/4K2R w K - 0 1';
    String? clip = pasted;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return clip == null ? null : {'text': clip};
        }
        return null;
      },
    );
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ));

    await open(t);
    expect(field(t), start);
    await t.tap(find.byTooltip('Paste FEN'));
    await t.pump();
    expect(field(t), pasted);
    expect(board(t), pasted);

    clip = '';
    await t.tap(find.byTooltip('Paste FEN'));
    await t.pump();
    expect(field(t), pasted);
    expect(board(t), pasted);

    clip = null;
    await t.tap(find.byTooltip('Paste FEN'));
    await t.pump();
    expect(field(t), pasted);
    expect(board(t), pasted);
  });

  testWidgets('tapping the FEN field selects everything on focus', (t) async {
    await open(t);
    await t.tap(find.byType(TextField));
    await t.pump();
    final ctrl = t.widget<TextField>(find.byType(TextField)).controller!;
    expect(ctrl.selection, const TextSelection(baseOffset: 0, extentOffset: start.length));
    await t.tapAt(t.getTopLeft(find.byType(TextField)) + const Offset(16, 20));
    await t.pump();
    expect(ctrl.selection.isCollapsed, true);
  });

  testWidgets('Flip board button is in the AppBar', (t) async {
    await open(t);
    expect(t.widget<ChessBoard>(find.byType(ChessBoard)).flipped, false);
    await t.tap(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('Flip board')));
    await t.pump();
    expect(t.widget<ChessBoard>(find.byType(ChessBoard)).flipped, true);
  });

  testWidgets('Analyze is on screen without scrolling at 412x915', (t) async {
    await open(t, size: const Size(412, 915));
    final rect = t.getRect(find.byType(GreenButton));
    expect(rect.bottom, lessThanOrEqualTo(915));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(t.takeException(), isNull);
  });

  testWidgets('no overflow on small, landscape, large text or keyboard-covered screens', (t) async {
    for (final size in const [Size(320, 568), Size(640, 360)]) {
      await open(t, size: size);
      expect(t.takeException(), isNull);
    }
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await open(t, size: const Size(320, 568));
    expect(t.takeException(), isNull);
    await open(t, size: const Size(640, 360));
    expect(t.takeException(), isNull);
    t.view.viewInsets = const FakeViewPadding(bottom: 200);
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('home button opens the screen', (t) async {
    await open(t, home: const HomeScreen(), size: const Size(320, 1400));
    await t.tap(find.text('Analyze position'));
    await t.pumpAndSettle();
    expect(find.byType(PositionSetupScreen), findsOneWidget);
  });
}
