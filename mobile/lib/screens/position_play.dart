import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart' hide Badge;

import '../engine.dart' show analyzePositions;
import '../models.dart';
import '../review_logic.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/coach_bubble.dart';
import '../widgets/eval_bar.dart';
import '../widgets/green_button.dart';
import '../widgets/move_strips.dart';
import '../widgets/sfx.dart';

const _roles = {dc.Role.queen: 'Queen', dc.Role.rook: 'Rook', dc.Role.bishop: 'Bishop', dc.Role.knight: 'Knight'};

/// "Analyze position": play both sides from [fen] with the engine judging each move.
class PositionPlayScreen extends StatefulWidget {
  const PositionPlayScreen({super.key, required this.fen, this.eval});
  final String fen;
  /// Replaces the engine in tests.
  final Future<PositionEval> Function(String fen)? eval;

  @override
  State<PositionPlayScreen> createState() => _PositionPlayScreenState();
}

class _PositionPlayScreenState extends State<PositionPlayScreen> {
  // The line played so far; _fens[0] is the starting position and _idx the one on the board.
  late var _fens = [widget.fen];
  var _sans = <String>[], _ucis = <String>[];
  int _idx = 0;
  late bool _flipped = widget.fen.split(' ')[1] == 'b';
  bool _arrow = true;
  String? _selected;
  // Engine results by FEN, and the running searches (completing one cancels it).
  final _evals = <String, PositionEval>{}, _failed = <String>{};
  final _jobs = <String, Completer<void>>{};

  String get _fen => _fens[_idx];
  dc.Position get _pos => positionOf(_fen)!;

  static bool _over(dc.Position p) => p.isCheckmate || p.isStalemate || p.isInsufficientMaterial;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void dispose() {
    for (final job in _jobs.values) {
      job.complete();
    }
    super.dispose();
  }

  // Search the position on the board and its parent; drop everything else so fast moves don't queue up.
  void _sync() {
    final wanted = [if (_idx > 0) _fens[_idx - 1], _fen];
    _jobs.removeWhere((fen, job) {
      if (wanted.contains(fen)) return false;
      job.complete();
      return true;
    });
    for (final fen in wanted) {
      _failed.remove(fen); // coming back to a failed position retries it
      if (_evals.containsKey(fen) || _jobs.containsKey(fen)) continue;
      // Finished positions need no engine (it would invent a move for insufficient material).
      if (_over(positionOf(fen)!)) {
        _evals[fen] = PositionEval(fen, const []);
      } else {
        _search(fen, _jobs[fen] = Completer<void>());
      }
    }
  }

  Future<void> _search(String fen, Completer<void> job) async {
    try {
      final ev = widget.eval != null
          ? await widget.eval!(fen)
          : (await analyzePositions([fen], depth: 18, multiPv: 1, cancel: job.future, cancelled: () => job.isCompleted)).first;
      if (ev.lines.isEmpty) throw StateError('no engine lines');
      if (mounted) setState(() => _evals[fen] = ev);
    } catch (_) {
      // A cancelled search is no longer in _jobs, so it isn't a failure.
      if (mounted && identical(_jobs[fen], job)) setState(() => _failed.add(fen));
    }
    if (identical(_jobs[fen], job)) _jobs.remove(fen);
  }

  void _goTo(int i) {
    final n = i.clamp(0, _sans.length);
    if (n == _idx) return;
    final forward = n > _idx;
    setState(() {
      _idx = n;
      _selected = null;
      _sync();
    });
    if (forward) playMoveSound(_sans[n - 1]);
  }

  // The same move as before steps forward; a different one replaces the rest of the line.
  void _commit(({String fen, String san, String uci}) move) {
    if (_ucis.elementAtOrNull(_idx) == move.uci) return _goTo(_idx + 1);
    setState(() {
      _fens = [..._fens.take(_idx + 1), move.fen];
      _sans = [..._sans.take(_idx), move.san];
      _ucis = [..._ucis.take(_idx), move.uci];
      _idx++;
      _selected = null;
      _sync();
    });
    playMoveSound(move.san);
  }

  Future<void> _userMove(String from, String to) async {
    final fen = _fen, pos = _pos;
    var move = playSquares(pos, from, to);
    if (move == null) return;
    if (move.uci.length == 5) {
      setState(() => _selected = null);
      final role = await _pickPromotion(pos.turn == dc.Side.white ? 'w' : 'b');
      if (!mounted || role == null || _fen != fen) return;
      move = playSquares(pos, from, to, promotion: role)!;
    }
    _commit(move);
  }

  Future<dc.Role?> _pickPromotion(String color) => showDialog<dc.Role>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Promote to'),
      children: [
        for (final MapEntry(key: role, value: name) in _roles.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(role),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  ExcludeSemantics(child: SvgPicture.asset('assets/pieces/$color${role.letter.toUpperCase()}.svg', width: 40, height: 40)),
                  const SizedBox(width: 16),
                  Text(name, style: const TextStyle(fontSize: 18)),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  void _playBest(String uci) {
    final move = playSquares(
      _pos,
      uci.substring(0, 2),
      uci.substring(2, 4),
      promotion: uci.length > 4 ? dc.Role.fromChar(uci[4])! : dc.Role.queen,
    );
    if (move != null) _commit(move);
  }

  void _tapSquare(String sq) {
    final pos = _pos;
    final mine = pos.board.sideAt(dc.Square.fromName(sq)) == pos.turn;
    final from = _selected;
    if (from != null && !mine) {
      setState(() => _selected = null);
      _userMove(from, sq);
    } else {
      setState(() => _selected = mine ? sq : null);
    }
  }

  CoachBubble _bubble(dc.Position pos) {
    final side = pos.turn == dc.Side.white ? 'White' : 'Black';
    final result = pos.isCheckmate
        ? 'Checkmate. ${pos.turn == dc.Side.white ? 'Black' : 'White'} wins.'
        : pos.isStalemate
        ? 'Stalemate. It’s a draw.'
        : pos.isInsufficientMaterial
        ? 'Draw: insufficient material.'
        : null;
    final failed = _failed.contains(_fen);
    if (_idx == 0) {
      final hint = failed
          ? '\nEngine unavailable.'
          : result == null && !_evals.containsKey(_fen)
          ? '\nThinking…'
          : '';
      return CoachBubble(fill: true, text: result ?? '$side to move. Drag or tap a piece.$hint');
    }
    final prev = _fens[_idx - 1], before = _evals[prev], after = _evals[_fen], san = _sans[_idx - 1];
    if (before == null || after == null) {
      final status = '$san: ${failed || _failed.contains(prev) ? 'engine unavailable' : 'Thinking…'}';
      return CoachBubble(fill: true, text: result == null ? status : '$result\n$status');
    }
    final badge = sidelineBadge(before, after, _ucis[_idx - 1]);
    final bestUci = before.lines.firstOrNull?.uci;
    final best = badge != Badge.best && bestUci != null && bestUci != _ucis[_idx - 1] ? uciToSan(prev, bestUci) : null;
    return CoachBubble(
      fill: true,
      badge: badge,
      title: '$san ${badgeMeta[badge]!.phrase}',
      eval: formatEval(whiteEvalOf(after)),
      text: [if (best != null) 'Best was $best', result ?? '$side to move.'].join('\n'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = _pos;
    final over = _over(pos);
    final bubble = _bubble(pos);
    final best = over ? null : _evals[_fen]?.lines.firstOrNull?.uci;
    final known = _evals[_fen] ?? (_idx > 0 ? _evals[_fens[_idx - 1]] : null);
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
      body: LayoutBuilder(
        builder: (_, c) {
          final wide = c.maxWidth > c.maxHeight;
          final size = wide
              ? math.max(100.0, math.min(c.maxHeight - 8, c.maxWidth * 0.55 - kEvalBarWidth))
              : math.min(c.maxWidth - kEvalBarWidth - 16, c.maxHeight * 0.55);
          final coach = Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Semantics(liveRegion: true, child: bubble),
          );
          final board = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              EvalBar(ev: known == null ? const WhiteEval(0, null) : whiteEvalOf(known), height: size, flipped: _flipped),
              ChessBoard(
                fen: _fen,
                size: size,
                flipped: _flipped,
                lastMove: _idx > 0 ? _ucis[_idx - 1] : null,
                badge: bubble.badge,
                arrows: _arrow && best != null ? [best] : const [],
                selected: _selected,
                onTap: over ? null : _tapSquare,
                onMove: over ? null : _userMove,
                onSwipe: (d) => _goTo(_idx + d),
              ),
            ],
          );
          final controls = SafeArea(
            top: false,
            child: Column(
              children: [
                LineMoveStrip(startFen: widget.fen, sans: _sans, index: _idx, onStep: _goTo),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => setState(() => _arrow = !_arrow),
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 88,
                          height: 56,
                          // Scales down rather than wrap with large system fonts.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              children: [
                                Icon(_arrow ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 26, color: kMuted),
                                Text(_arrow ? 'Hide arrow' : 'Show arrow', style: const TextStyle(fontSize: 12, color: kMuted)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: GreenButton('Play best', onPressed: best == null ? null : () => _playBest(best))),
                    ],
                  ),
                ),
              ],
            ),
          );
          if (wide) {
            return Row(
              children: [
                SizedBox(width: size + kEvalBarWidth, child: Center(child: board)),
                Expanded(child: Column(children: [Expanded(child: coach), controls])),
              ],
            );
          }
          return Column(
            children: [
              // Fixed-height coach area (scrolls inside; shrinks on short screens) so the board never resizes.
              Flexible(child: SizedBox(height: 170, child: coach)),
              Center(child: board),
              controls,
            ],
          );
        },
      ),
    );
  }
}
