import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../position_setup.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/green_button.dart';
import 'position_history.dart';
import 'position_play.dart';

const _emptyBoard = '8/8/8/8/8/8/8/8 w - - 0 1';
const _trayRoles = [Role.king, Role.queen, Role.rook, Role.bishop, Role.knight, Role.pawn];
const _maxWidth = 480.0; // content width cap on tablets, without the side padding
const _trayColor = Color(0xFF716D68); // warm graphite light enough to outline the black pieces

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
  final _fieldKey = GlobalKey(); // keeps focus when the layout changes between portrait and landscape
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
    } catch (_) {} // unreadable counts as empty
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Nothing to paste. Copy a FEN first.')));
      return;
    }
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

  void _movePiece(String from, String to) {
    if (from == to) return;
    final src = Square.parse(from)!, dst = Square.parse(to)!;
    final piece = _setup.board.pieceAt(src);
    if (piece == null) return;
    _edit(board: _setup.board.removePieceAt(src).setPieceAt(dst, piece));
  }

  void _removePiece(String from) {
    _edit(board: _setup.board.removePieceAt(Square.parse(from)!));
  }

  /// The one selected look: a light fill (3:1 or more on the tray and the page) and a dark outline.
  BoxDecoration _picked(bool on) => BoxDecoration(
        color: on ? kLight : null,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: on ? kInk : Colors.transparent, width: 2),
      );

  Widget _tray(Side side) => Material(
        color: _trayColor,
        borderRadius: BorderRadius.circular(10),
        child: Row(children: [
          for (final role in _trayRoles) Expanded(child: _piece(Piece(color: side, role: role))),
        ]),
      );

  Widget _piece(Piece piece) => Semantics(
        button: true,
        selected: _pick == piece,
        label: '${_sideName(piece.color)} ${piece.role.name}',
        child: InkWell(
          onTap: () => setState(() => _pick = piece),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 48,
            padding: const EdgeInsets.all(3),
            decoration: _picked(_pick == piece),
            child: SvgPicture.asset('assets/pieces/${piece.color.name[0]}${piece.role.letter.toUpperCase()}.svg'),
          ),
        ),
      );

  Widget _tool(String label, IconData icon, VoidCallback onTap, {String? semanticsLabel, bool? selected}) {
    final color = selected == true ? kInk : kMuted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: _picked(selected == true),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 24, color: color),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, semanticsLabel: semanticsLabel, style: TextStyle(fontSize: 12, color: color)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _swatch(Side side) => Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: side == Side.white ? Colors.white : Colors.black,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: kMuted, width: 1.5),
        ),
      );

  Widget _castle(Side side, String label, Square rook) {
    final selected = _setup.castlingRights.has(rook);
    return FilterChip(
      label: Text(label, semanticsLabel: '${_sideName(side)} $label'),
      selected: selected,
      selectedColor: kCard,
      backgroundColor: kBg,
      checkmarkColor: kGreen,
      side: BorderSide(color: selected ? kCard : kTrack),
      labelStyle: TextStyle(color: selected ? Colors.white : kMuted),
      onSelected: (_) => _toggleCastling(rook),
    );
  }

  /// Only the rights the pieces allow; null when there are none.
  Widget? _castling() {
    final possible = homeCastling(_setup.board);
    if (possible.isEmpty) return null;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.only(top: 14, right: 12),
        child: Text('Castling', style: TextStyle(fontSize: 13, color: kMuted)),
      ),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (side, short, long) in const [(Side.white, Square.h1, Square.a1), (Side.black, Square.h8, Square.a8)])
            if (possible.has(short) || possible.has(long))
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                _swatch(side),
                if (possible.has(short)) _castle(side, 'O-O', short),
                if (possible.has(long)) _castle(side, 'O-O-O', long),
              ]),
        ]),
      ),
    ]);
  }

  /// Everything under the trays and board.
  List<Widget> _controls() {
    final castling = _castling();
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _tool('Erase', Icons.highlight_remove, () => setState(() => _pick = null), semanticsLabel: 'Eraser', selected: _pick == null),
        _tool('Start', Icons.restart_alt, () => _show(Setup.standard), semanticsLabel: 'Start position'),
        _tool('Clear', Icons.delete_outline, () => _show(Setup.parseFen(_emptyBoard)), semanticsLabel: 'Clear board'),
        _tool('Paste FEN', Icons.content_paste, _paste),
      ]),
      const SizedBox(height: 12),
      SegmentedButton<Side>(
        showSelectedIcon: false,
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
          side: const WidgetStatePropertyAll(BorderSide(color: kTrack)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kGreen : kCard),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kInk : Colors.white),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        ),
        segments: [
          for (final side in Side.values) ButtonSegment(value: side, icon: _swatch(side), label: FittedBox(fit: BoxFit.scaleDown, child: Text('${_sideName(side)} to move'))),
        ],
        selected: {_setup.turn},
        onSelectionChanged: (s) => _edit(turn: s.first),
      ),
      if (castling != null) ...[const SizedBox(height: 12), castling],
      const SizedBox(height: 12),
      Semantics(
        label: 'FEN',
        child: TextField(
          key: _fieldKey,
          controller: _text,
          focusNode: _focus,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          style: const TextStyle(fontSize: 14),
          decoration: const InputDecoration(
            hintText: 'Paste a FEN',
            hintStyle: TextStyle(color: kMuted),
            filled: true,
            fillColor: kCard,
            border: OutlineInputBorder(borderSide: BorderSide.none),
          ),
          onChanged: _onFenChanged,
        ),
      ),
    ];
  }

  Widget _footer() {
    final position = positionFen(_text.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (position.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.error_outline, size: 18, color: kDanger),
                const SizedBox(width: 6),
                Flexible(child: Text(position.error!, style: const TextStyle(color: kDanger))),
              ]),
            ),
          ),
        GreenButton(
          'Analyze',
          onPressed: position.fen == null
              ? null
              : () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PositionPlayScreen(fen: position.fen!))),
        ),
      ],
    );
  }

  /// A scrolling column with Analyze pinned under it, or at its end when [pinned] is false.
  Widget _panel(List<Widget> children, {bool pinned = true}) {
    Widget capped(EdgeInsets padding, List<Widget> children) => Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _maxWidth + padding.horizontal),
            child: Padding(
              padding: padding,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        );
    return Column(children: [
      Expanded(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            child: capped(const EdgeInsets.fromLTRB(16, 8, 16, 8), [
              ...children,
              if (!pinned) ...[const SizedBox(height: 12), _footer()],
            ]),
          ),
        ),
      ),
      if (pinned) capped(const EdgeInsets.fromLTRB(16, 8, 16, 16), [_footer()]),
    ]);
  }

  Widget _board(double size) => ChessBoard(
        fen: _setup.fen,
        size: size,
        flipped: _flipped,
        onTap: _tap,
        onMove: _movePiece,
        onDropOffBoard: _removePiece,
        freeDrag: true,
      );

  @override
  Widget build(BuildContext context) {
    // The screen's shape, not the body's: the keyboard must not switch layouts.
    final media = MediaQuery.of(context);
    final wide = media.size.width > media.size.height;
    final top = _tray(_flipped ? Side.white : Side.black), bottom = _tray(_flipped ? Side.black : Side.white);
    const gap = SizedBox(height: 6);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analyze position'),
        actions: [
          IconButton(
            tooltip: 'History',
            onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PositionHistoryScreen())),
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Flip board',
            onPressed: () => setState(() => _flipped = !_flipped),
            icon: const Icon(Icons.swap_vert),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, c) {
            if (!wide) {
              final size = min(_maxWidth, c.maxWidth - 32);
              // With the keyboard up and large text there may be no room to pin Analyze.
              return _panel(
                [top, gap, Center(child: _board(size)), gap, bottom, const SizedBox(height: 12), ..._controls()],
                pinned: c.maxHeight >= 160 * MediaQuery.textScalerOf(context).scale(1),
              );
            }
            // Fills the height the screen has without the keyboard, leaving the column at least 240.
            final size = max(0.0, min(media.size.height - media.viewPadding.vertical - kToolbarHeight - 16, c.maxWidth - 240 - 48));
            return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 0, 0),
                child: SizedBox(width: size, height: max(0, c.maxHeight - 8), child: SingleChildScrollView(child: _board(size))),
              ),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxWidth + 32),
                  // With the keyboard up there is no room to pin Analyze.
                  child: _panel([top, gap, bottom, const SizedBox(height: 12), ..._controls()], pinned: media.viewInsets.bottom == 0),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}
