import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../position_setup.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/green_button.dart';
import 'position_play.dart';

const _emptyBoard = '8/8/8/8/8/8/8/8 w - - 0 1';

String _sideName(Side s) => s == Side.white ? 'White' : 'Black';

/// Builds a position by hand or from a FEN, then opens it for analysis.
class PositionSetupScreen extends StatefulWidget {
  const PositionSetupScreen({super.key});

  @override
  State<PositionSetupScreen> createState() => _PositionSetupScreenState();
}

class _PositionSetupScreenState extends State<PositionSetupScreen> {
  Setup _setup = Setup.standard; // what the board shows; may be illegal
  late final _text = TextEditingController(text: _setup.fen);
  final _focus = FocusNode();
  Piece? _pick = Piece.whitePawn; // null is the eraser
  bool _flipped = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focus.hasFocus) {
          _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
        }
      });
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  // Unreadable text leaves the board as it was.
  void _onFenChanged(String text) => setState(() => _setup = readSetup(text) ?? _setup);

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      return;
    }
    if (!mounted || text == null || text.isEmpty) return;
    _text.text = text;
    _onFenChanged(text);
  }

  void _show(Setup setup) => setState(() {
        _setup = setup;
        _text.text = setup.fen;
      });

  /// A board or side-to-move edit: en passant and the move counters no longer apply.
  void _edit({Board? board, Side? turn}) {
    final b = board ?? _setup.board;
    _show(Setup(
      board: b,
      turn: turn ?? _setup.turn,
      castlingRights: _setup.castlingRights & homeCastling(b),
      halfmoves: 0,
      fullmoves: 1,
    ));
  }

  void _toggleCastling(Square rook) => _show(Setup(
        board: _setup.board,
        turn: _setup.turn,
        castlingRights: _setup.castlingRights.toggleSquare(rook),
        epSquare: _setup.epSquare,
        halfmoves: _setup.halfmoves,
        fullmoves: _setup.fullmoves,
      ));

  void _tap(String name) {
    final square = Square.parse(name)!, pick = _pick;
    _edit(
      board: pick == null || _setup.board.pieceAt(square) == pick
          ? _setup.board.removePieceAt(square)
          : _setup.board.setPieceAt(square, pick),
    );
  }

  Widget _tool(Piece? piece) {
    final selected = _pick == piece;
    return Semantics(
      button: true,
      selected: selected,
      label: piece == null ? 'Eraser' : '${_sideName(piece.color)} ${piece.role.name}',
      child: InkWell(
        onTap: () => setState(() => _pick = piece),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: selected ? kSelect : kBoardDark,
            border: Border.all(color: kBg, width: 2),
          ),
          child: piece == null
              ? Icon(Icons.backspace_outlined, color: selected ? kInk : Colors.white)
              : SvgPicture.asset('assets/pieces/${piece.color.name[0]}${piece.role.letter.toUpperCase()}.svg'),
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        child: Text(label),
      );

  Widget _castle(String label, Square rook) {
    final selected = _setup.castlingRights.has(rook);
    return FilterChip(
      label: Text(label),
      selected: selected,
      selectedColor: kGreen,
      checkmarkColor: kInk,
      labelStyle: TextStyle(color: selected ? kInk : null),
      onSelected: homeCastling(_setup.board).has(rook) ? (_) => _toggleCastling(rook) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final position = positionFen(_text.text);
    // Leaves room to scroll past the board in landscape.
    final boardMax = min(480.0, max(240.0, MediaQuery.sizeOf(context).height * 0.7));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analyze position'),
        actions: [
          IconButton(
            tooltip: 'Flip board',
            onPressed: () => setState(() => _flipped = !_flipped),
            icon: const Icon(Icons.swap_vert),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _text,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 3,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: 'FEN',
                      hintText: 'Paste a FEN',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Paste FEN',
                        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                        onPressed: _paste,
                        icon: const Icon(Icons.content_paste),
                      ),
                    ),
                    onChanged: _onFenChanged,
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: LayoutBuilder(
                      builder: (_, c) => ChessBoard(fen: _setup.fen, size: min(c.maxWidth, boardMax), flipped: _flipped, onTap: _tap),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    // Six per row: white pieces, black pieces, eraser.
                    child: SizedBox(
                      width: 288,
                      child: Wrap(children: [
                        for (final side in Side.values)
                          for (final role in Role.values) _tool(Piece(color: side, role: role)),
                        _tool(null),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                    _button('Start position', () => _show(Setup.standard)),
                    _button('Clear', () => _show(Setup.parseFen(_emptyBoard))),
                  ]),
                  const SizedBox(height: 12),
                  SegmentedButton<Side>(
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
                      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
                      backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kGreen : kCard),
                      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kInk : Colors.white),
                      textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                    segments: const [
                      ButtonSegment(value: Side.white, label: Text('White to move')),
                      ButtonSegment(value: Side.black, label: Text('Black to move')),
                    ],
                    selected: {_setup.turn},
                    onSelectionChanged: (s) => _edit(turn: s.first),
                  ),
                  const SizedBox(height: 8),
                  Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                    _castle('White O-O', Square.h1),
                    _castle('White O-O-O', Square.a1),
                    _castle('Black O-O', Square.h8),
                    _castle('Black O-O-O', Square.a8),
                  ]),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (position.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(position.error!, textAlign: TextAlign.center, style: const TextStyle(color: kDanger)),
                      ),
                    ),
                  GreenButton(
                    'Analyze',
                    onPressed: position.fen == null
                        ? null
                        : () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PositionPlayScreen(fen: position.fen!))),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
