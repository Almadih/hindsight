import 'package:dartchess/dartchess.dart' show Side;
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
  // Chips read "O-O" on screen and "White O-O" to screen readers.
  Finder castle(String label) =>
      find.ancestor(of: find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == label), matching: find.byType(FilterChip));
  FilterChip chip(WidgetTester t, String label) => t.widget<FilterChip>(castle(label));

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
    expect(castle('White O-O'), findsNothing);
    expect(chip(t, 'White O-O-O').selected, true);
    await pick(t, 'White rook');
    await tapSquare(t, 'h1'); // the right stays off until asked for
    expect(chip(t, 'White O-O').selected, false);
    await t.tap(castle('White O-O'));
    await t.pump();
    expect(field(t), start);
    await t.tap(find.text('Clear'));
    await t.pump();
    expect(find.text('Castling'), findsNothing);
    expect(find.byType(FilterChip), findsNothing);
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

  testWidgets('Paste replaces the text and updates the board; nothing to paste says so', (t) async {
    const pasted = '4k3/8/8/8/8/8/8/4K2R w K - 0 1';
    String? clip = pasted;
    var fail = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          if (fail) throw PlatformException(code: 'no');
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
    await t.tap(find.text('Paste FEN'));
    await t.pump();
    expect(field(t), pasted);
    expect(board(t), pasted);

    for (final (value, throws) in const [('', false), (null, false), (' ', false), (pasted, true)]) {
      clip = value;
      fail = throws;
      await t.tap(find.text('Paste FEN'));
      await t.pumpAndSettle();
      expect(find.text('Nothing to paste. Copy a FEN first.'), findsOneWidget, reason: '$value $throws');
      expect(field(t), pasted);
      expect(board(t), pasted);
    }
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

  testWidgets('trays sit around the board and swap on flip', (t) async {
    final h = t.ensureSemantics();
    await open(t, size: const Size(376, 830));
    double y(String label) => t.getCenter(find.bySemanticsLabel(label)).dy;
    final board = t.getRect(find.byType(ChessBoard));
    expect(y('Black king'), lessThan(board.top));
    expect(y('White king'), greaterThan(board.bottom));
    await t.tap(find.byTooltip('Flip board'));
    await t.pump();
    expect(y('White king'), lessThan(board.top));
    expect(y('Black king'), greaterThan(board.bottom));
    h.dispose();
  });

  testWidgets('tools, side to move and Analyze are visible without scrolling at 376x830', (t) async {
    t.view.padding = const FakeViewPadding(top: 36, bottom: 24);
    await open(t, size: const Size(376, 830));
    for (final fen in [start, 'junk']) {
      await enter(t, fen);
      final button = t.getRect(find.byType(GreenButton));
      expect(button.bottom, lessThanOrEqualTo(830 - 24));
      expect(t.getRect(find.byType(SegmentedButton<Side>)).bottom, lessThan(button.top - 8));
    }
  });

  testWidgets('no overflow at any size, text scale or keyboard, with or without an error', (t) async {
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    const sizes = [Size(320, 568), Size(376, 830), Size(412, 915), Size(640, 360), Size(800, 1280), Size(1280, 800)];
    for (final scale in const [1.0, 2.0]) {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      for (final size in sizes) {
        for (final fen in [start, '8/8/8/8/8/8/8/4K3']) {
          await t.pumpWidget(const SizedBox());
          await open(t, size: size);
          await enter(t, fen);
          expect(t.takeException(), isNull, reason: '$size x$scale $fen');
          t.view.viewInsets = const FakeViewPadding(bottom: 200);
          await t.pump();
          expect(t.takeException(), isNull, reason: '$size x$scale $fen keyboard');
          t.view.resetViewInsets();
        }
      }
    }
  });

  testWidgets('the focused FEN field stays above the keyboard', (t) async {
    for (final size in const [Size(320, 568), Size(376, 830), Size(640, 360)]) {
      await t.pumpWidget(const SizedBox());
      await open(t, size: size);
      await t.ensureVisible(find.byType(TextField));
      await t.pumpAndSettle();
      await t.tap(find.byType(TextField));
      await t.pump();
      t.view.viewInsets = const FakeViewPadding(bottom: 200);
      await t.pumpAndSettle();
      await enter(t, '4k3/8/8/8/8/8/8/4K3'); // castling disappears above the field
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, true, reason: '$size');
      final field = t.getRect(find.byType(TextField));
      expect(field.top, greaterThanOrEqualTo(t.getRect(find.byType(AppBar)).bottom), reason: '$size');
      // Portrait keeps Analyze pinned above the keyboard, so the field must clear it too.
      final portrait = size.height > size.width;
      expect(field.bottom, lessThanOrEqualTo(portrait ? t.getRect(find.byType(GreenButton)).top : size.height - 200),
          reason: '$size');
      t.view.resetViewInsets();
    }
  });

  testWidgets('FEN field and Analyze are labelled for screen readers', (t) async {
    final h = t.ensureSemantics();
    await open(t);
    final fen = t.getSemantics(find.byType(TextField));
    expect(fen.label, 'FEN');
    expect(fen.flagsCollection.isTextField, true);
    expect(fen.value, start);
    for (final on in [true, false]) {
      if (!on) await enter(t, 'junk');
      expect(
        t.getSemantics(find.byType(GreenButton)),
        isSemantics(label: 'Analyze', isButton: true, hasEnabledState: true, isEnabled: on),
      );
    }
    h.dispose();
  });

  testWidgets('the picked piece and Erase stand out from their background', (t) async {
    final h = t.ensureSemantics();
    await open(t);
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    Color? fill(Finder f) =>
        (t.widget<Container>(find.descendant(of: f, matching: find.byType(Container)).first).decoration! as BoxDecoration).color;
    final tray = t.widget<Material>(find.ancestor(of: find.bySemanticsLabel('White pawn'), matching: find.byType(Material)).first).color!;
    expect(contrast(fill(find.bySemanticsLabel('White pawn'))!, tray), greaterThanOrEqualTo(3));
    await pick(t, 'Eraser');
    final erase = find.ancestor(of: find.text('Erase'), matching: find.byType(InkWell));
    expect(contrast(fill(erase)!, kBg), greaterThanOrEqualTo(3));
    expect(t.widget<Text>(find.text('Erase')).style!.color, kInk);
    h.dispose();
  });

  testWidgets('large text and keyboard on a small phone: the FEN field stays whole', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final bars in const [0.0, 24.0]) {
      for (final keyboard in const [260.0, 300.0]) {
        await t.pumpWidget(const SizedBox());
        t.view.resetViewInsets();
        t.view.padding = t.view.viewPadding = FakeViewPadding(top: bars, bottom: bars);
        await open(t, size: const Size(320, 568));
        await t.ensureVisible(find.byType(TextField));
        await t.pumpAndSettle();
        await t.tap(find.byType(TextField));
        await t.pump();
        t.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await t.pumpAndSettle();
        await enter(t, '4k3/8/8/8/8/8/PPPPPPPP/QQ2K3');
        await t.pumpAndSettle();
        final reason = 'bars $bars keyboard $keyboard';
        expect(t.takeException(), isNull, reason: reason);
        final field = t.getRect(find.byType(TextField));
        expect(field.top, greaterThanOrEqualTo(t.getRect(find.byType(AppBar)).bottom), reason: reason);
        expect(field.bottom, lessThanOrEqualTo(568 - keyboard), reason: reason);
      }
    }
  });

  testWidgets('drags either side to move or capture and drops off board to remove', (t) async {
    await open(t);
    Offset squareCenter(String square) {
      final b = find.byType(ChessBoard);
      final s = t.getSize(b).width / 8;
      return t.getTopLeft(b) + Offset((square.codeUnitAt(0) - 97 + .5) * s, (8.5 - int.parse(square[1])) * s);
    }

    // Drag Black's queen from d8 onto White's queen on d1 while White is to move.
    final g1 = await t.startGesture(squareCenter('d8'));
    await g1.moveTo(squareCenter('d1'));
    await g1.up();
    await t.pump();
    expect(field(t), 'rnb1kbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBqKBNR w KQkq - 0 1');

    // Drag White's king-side rook off the board to remove it and drop its castling right.
    final boardRect = t.getRect(find.byType(ChessBoard));
    final g2 = await t.startGesture(squareCenter('h1'));
    await g2.moveTo(Offset(boardRect.right + 20, squareCenter('h1').dy));
    await g2.up();
    await t.pump();
    expect(field(t), 'rnb1kbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBqKBN1 w Qkq - 0 1');
  });

  // Real fingers move a few pixels per event, so a scroll view gets to compete for the gesture.
  Future<void> swipe(WidgetTester t, Offset from, Offset delta) async {
    final g = await t.startGesture(from);
    final steps = (delta.distance / 5).ceil();
    for (var i = 0; i < steps; i++) {
      await g.moveBy(delta / steps.toDouble());
    }
    await g.up();
    await t.pumpAndSettle();
  }

  Offset center(WidgetTester t, String square) {
    final b = find.byType(ChessBoard);
    final s = t.getSize(b).width / 8;
    return t.getTopLeft(b) + Offset((square.codeUnitAt(0) - 97 + .5) * s, (8.5 - int.parse(square[1])) * s);
  }

  ScrollPosition scroll(WidgetTester t) =>
      t.state<ScrollableState>(find.ancestor(of: find.byType(ChessBoard), matching: find.byType(Scrollable)).first).position;

  for (final size in const [Size(390, 760), Size(360, 600)]) {
    testWidgets('stepped drags beat the scroll view at $size', (t) async {
      await open(t, size: size);
      Future<void> drag(String from, String to) => swipe(t, center(t, from), center(t, to) - center(t, from));
      await drag('e2', 'e4');
      expect(field(t), 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 1');
      await drag('d7', 'd5');
      await drag('b1', 'd4');
      expect(field(t), 'rnbqkbnr/ppp1pppp/8/3p4/3NP3/8/PPPP1PPP/R1BQKBNR w KQkq - 0 1');
      // Off the top, then a short drag into the narrow left margin.
      final s = t.getSize(find.byType(ChessBoard)).width / 8;
      await swipe(t, center(t, 'e8'), Offset(0, -s));
      await swipe(t, center(t, 'a2'), const Offset(-32, 0));
      expect(field(t), 'rnbq1bnr/ppp1pppp/8/3p4/3NP3/8/1PPP1PPP/R1BQKBNR w KQ - 0 1');
      expect(scroll(t).pixels, 0);
    });
  }

  testWidgets('taps still edit, and a drag from an empty square scrolls', (t) async {
    final h = t.ensureSemantics();
    await open(t, size: const Size(360, 600));
    await pick(t, 'White queen');
    await tapSquare(t, 'e4');
    await swipe(t, center(t, 'e2'), const Offset(3, -4)); // a wobbly tap on a piece
    expect(field(t), 'rnbqkbnr/pppppppp/8/8/4Q3/8/PPPPQPPP/RNBQKBNR w KQkq - 0 1');
    await pick(t, 'Eraser');
    await tapSquare(t, 'e4');
    await tapSquare(t, 'e2');
    const erased = 'rnbqkbnr/pppppppp/8/8/8/8/PPPP1PPP/RNBQKBNR w KQkq - 0 1';
    expect(field(t), erased);
    expect(scroll(t).pixels, 0);
    await swipe(t, center(t, 'e5'), const Offset(0, -100));
    expect(scroll(t).pixels, greaterThan(0));
    expect(field(t), erased);
    h.dispose();
  });

  testWidgets('home button opens the screen', (t) async {
    await open(t, home: const HomeScreen(), size: const Size(320, 1400));
    await t.tap(find.text('Analyze position'));
    await t.pumpAndSettle();
    expect(find.byType(PositionSetupScreen), findsOneWidget);
  });
}
