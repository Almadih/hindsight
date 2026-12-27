import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/screens/position_setup.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/board.dart';
import 'package:material_ui/material_ui.dart';

Set<String> moves(WidgetTester tester) => {
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    if (s.properties.hint?.contains('possible move') ?? false) s.properties.label!.substring(0, 2),
};

Future<void> pump(WidgetTester tester, String fen, String? selected, {bool flipped = false, bool movable = true}) =>
    tester.pumpWidget(MaterialApp(
      home: Center(
        child: ChessBoard(
          fen: fen,
          size: 376,
          selected: selected,
          flipped: flipped,
          onTap: (_) {},
          onMove: movable ? (_, _) {} : null,
        ),
      ),
    ));

void main() {
  const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
  const cases = <String, (String, String, Set<String>)>{
    'plain piece': (start, 'g1', {'f3', 'h3'}),
    'Black to move': ('rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1', 'b8', {'a6', 'c6'}),
    'side not to move': (start, 'g8', {}),
    'capture': ('4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1', 'e4', {'d5', 'e5'}),
    'pinned piece': ('4r1k1/8/8/8/8/8/4R3/4K3 w - - 0 1', 'e2', {'e3', 'e4', 'e5', 'e6', 'e7', 'e8'}),
    'check evasion': ('4r1k1/8/8/8/8/8/3B4/4K3 w - - 0 1', 'd2', {'e3'}),
    'castling marks g1, not the rook': ('4k3/8/8/8/8/8/8/4K2R w K - 0 1', 'e1', {'d1', 'd2', 'e2', 'f1', 'f2', 'g1'}),
    'Black castles long': ('r3k3/8/8/8/8/8/8/4K3 b q - 0 1', 'e8', {'c8', 'd7', 'd8', 'e7', 'f7', 'f8'}),
    'en passant': ('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1', 'e5', {'d6', 'e6'}),
    'promotion': ('1n5k/P7/8/8/8/8/8/K7 w - - 0 1', 'a7', {'a8', 'b8'}),
    'unparsable position': ('8/8/8/8/8/8/8/4K3 w - - 0 1', 'e1', {}),
  };

  for (final MapEntry(key: name, value: (fen, from, want)) in cases.entries) {
    testWidgets(name, (tester) async {
      for (final flipped in [false, true]) {
        await pump(tester, fen, from, flipped: flipped);
        expect(moves(tester), want);
      }
    });
  }

  testWidgets('nothing without onMove, or on the setup board', (tester) async {
    await pump(tester, start, 'g1', movable: false);
    expect(moves(tester), isEmpty);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const PositionSetupScreen()));
    await tester.tap(find.byType(ChessBoard));
    await tester.pump();
    expect(moves(tester), isEmpty);
  });

  testWidgets('a dragged piece wins over the selection, and cancel restores it', (tester) async {
    await pump(tester, start, 'g1');
    final board = tester.getTopLeft(find.byType(ChessBoard));
    // b1: start left of centre so the post-slop pan position is still on b1.
    final drag = await tester.startGesture(board + const Offset(47 + 3, 7 * 47 + 23));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(moves(tester), {'a3', 'c3'});
    await drag.moveBy(const Offset(0, -20));
    await drag.cancel();
    await tester.pump();
    expect(moves(tester), {'f3', 'h3'});
  });

  testWidgets('freeDrag allows dragging either side anywhere with no legal-move dots', (tester) async {
    final moved = <(String, String)>[];
    final dropped = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: ChessBoard(
          fen: start,
          size: 320,
          selected: 'g1',
          freeDrag: true,
          onTap: (_) {},
          onMove: (from, to) => moved.add((from, to)),
          onDropOffBoard: dropped.add,
        ),
      ),
    ));
    expect(moves(tester), isEmpty);
    final board = tester.getTopLeft(find.byType(ChessBoard));
    const s = 40.0;
    Offset center(int file, int rank) => board + Offset((file + .5) * s, (7 - rank + .5) * s);

    // Drag Black's rook from a8 to e4 while it is White's turn.
    final g1 = await tester.startGesture(center(0, 7));
    await g1.moveTo(center(4, 3));
    await tester.pump();
    expect(moves(tester), isEmpty);
    await g1.up();
    await tester.pump();
    expect(moved, [('a8', 'e4')]);
    expect(dropped, isEmpty);

    // Drag White's knight from g1 to a7.
    final g2 = await tester.startGesture(center(6, 0));
    await g2.moveTo(center(0, 6));
    await tester.pump();
    expect(moves(tester), isEmpty);
    await g2.up();
    await tester.pump();
    expect(moved, [('a8', 'e4'), ('g1', 'a7')]);
    expect(dropped, isEmpty);

    // Dragging an empty square does not fire onMove or onDropOffBoard.
    final g3 = await tester.startGesture(center(3, 3));
    await g3.moveTo(center(3, 5));
    await g3.up();
    await tester.pump();
    expect(moved, hasLength(2));
    expect(dropped, isEmpty);
  });

  testWidgets('freeDrag dropping off board calls onDropOffBoard instead of onMove', (tester) async {
    final moved = <(String, String)>[];
    final dropped = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: ChessBoard(
          fen: start,
          size: 320,
          freeDrag: true,
          onMove: (from, to) => moved.add((from, to)),
          onDropOffBoard: dropped.add,
        ),
      ),
    ));
    final board = tester.getTopLeft(find.byType(ChessBoard));
    const s = 40.0;
    final g = await tester.startGesture(board + const Offset(0.5 * s, 7.5 * s));
    await g.moveTo(board + const Offset(-20, 7.5 * s));
    await g.up();
    await tester.pump();
    expect(moved, isEmpty);
    expect(dropped, ['a1']);
  });
}
