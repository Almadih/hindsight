import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:share_plus/share_plus.dart';

import '../engine.dart' show analyzePositions;
import '../models.dart';
import '../position_history.dart';
import '../prefs.dart';
import '../review_logic.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/coach_bubble.dart';
import '../widgets/eval_bar.dart';
import '../widgets/green_button.dart';
import '../widgets/move_strips.dart';
import '../widgets/sfx.dart';

const _roles = {dc.Role.queen: 'Queen', dc.Role.rook: 'Rook', dc.Role.bishop: 'Bishop', dc.Role.knight: 'Knight'};

/// Engine depth used by position analysis, following the user's analysis quality setting.
int positionAnalysisDepth() => qualityDepth[quality] ?? 14;

/// "Analyze position": play both sides from [fen] with the engine judging each move.
class PositionPlayScreen extends StatefulWidget {
  const PositionPlayScreen({super.key, required this.fen, this.initialMoves = const [], this.eval});
  final String fen;
  /// Optional UCI moves to resume from; opens on the last move of the line.
  final List<String> initialMoves;
  /// Replaces the engine in tests.
  final Future<PositionEval> Function(String fen)? eval;

  @override
  State<PositionPlayScreen> createState() => _PositionPlayScreenState();
}

class _PositionPlayScreenState extends State<PositionPlayScreen> {
  // The line played so far; _fens[0] is the starting position and _idx the one on the board.
  late List<String> _fens;
  late List<String> _sans;
  late List<String> _ucis;
  late int _idx;
  // Previous moves saved by this screen session, so branching replaces its own entry.
  List<String>? _savedMoves;
  late bool _flipped = widget.fen.split(' ')[1] == 'b';
  bool _showBest = true;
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
    final line = replayLine(widget.fen, widget.initialMoves);
    _fens = line.fens;
    _sans = line.sans;
    _ucis = line.ucis;
    _idx = _sans.length;
    _savedMoves = savePosition(
      widget.fen,
      _ucis,
      replaces: widget.initialMoves.isNotEmpty ? List.unmodifiable(_ucis) : null,
    );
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
          : (await analyzePositions(
              [fen],
              depth: positionAnalysisDepth(),
              multiPv: 1,
              cancel: job.future,
              cancelled: () => job.isCompleted,
            )).first;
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
    _savedMoves = savePosition(widget.fen, _ucis, replaces: _savedMoves);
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
      final promoted = playSquares(pos, from, to, promotion: role);
      if (promoted == null) return;
      move = promoted;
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
      setState(() => _selected = mine && sq != from ? sq : null);
    }
  }

  CoachBubble _bubble(dc.Position pos) {
    final side = pos.turn == dc.Side.white ? 'White' : 'Black';
    final result = _resultText(pos);
    if (_idx == 0) {
      final hint = _failed.contains(_fen) ? 'Engine unavailable' : 'Drag or tap a piece';
      return CoachBubble(fill: true, text: result ?? '$side to move. $hint.');
    }
    final prev = _fens[_idx - 1], before = _evals[prev], after = _evals[_fen], san = _sans[_idx - 1];
    if (before == null || after == null) {
      final failed = _failed.contains(_fen) || _failed.contains(prev);
      final status = failed ? '$san: engine unavailable' : 'Judging $san…';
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

  String? _resultText(dc.Position pos) => pos.isCheckmate
      ? 'Checkmate. ${pos.turn == dc.Side.white ? 'Black' : 'White'} wins.'
      : pos.isStalemate
      ? 'Stalemate. It’s a draw.'
      : pos.isInsufficientMaterial
      ? 'Draw: insufficient material.'
      : null;

  Widget _bestLineBar(dc.Position pos, bool over, {double? width}) {
    Widget child;
    String? semLabel;
    if (over) {
      child = const SizedBox.shrink();
      semLabel = null;
    } else if (_failed.contains(_fen)) {
      child = const Text('Engine unavailable', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: kMuted));
      semLabel = 'Engine unavailable';
    } else if (!_showBest) {
      child = const Text('Best line hidden', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: kMuted));
      semLabel = 'Best line hidden';
    } else {
      final ev = _evals[_fen];
      if (ev == null || ev.lines.isEmpty) {
        child = const Text('Thinking…', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: kMuted));
        semLabel = 'Thinking…';
      } else {
        final evalText = formatEval(whiteEvalOf(ev));
        final pv = followUpLine(_fen, ev.lines.first.pv);
        final moves = numberedMoves(_fen, pv.sans).join(' ');
        semLabel = moves.isEmpty ? 'Best line: $evalText' : 'Best line: $evalText $moves';
        child = Row(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown, // large text must not clip in the 44 px bar
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  evalText,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: kEvalWhite,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (moves.isNotEmpty) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  moves,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kLight,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        );
      }
    }
    final box = Container(
      width: width,
      height: 44,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(10)),
      child: child,
    );
    return semLabel == null ? box : Semantics(label: semLabel, excludeSemantics: true, child: box);
  }

  Widget _tb(String label, IconData icon, VoidCallback? onTap) {
    final c = onTap == null ? kDisabled : kMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 72, minHeight: 48, maxHeight: 56), // the button's height
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 26, color: c),
                Text(label, style: TextStyle(fontSize: 12, color: c)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _moveStrip() {
    if (_sans.isNotEmpty) {
      return LineMoveStrip(startFen: widget.fen, sans: _sans, index: _idx, onStep: _goTo);
    }
    return SizedBox(
      height: 48,
      child: Row(
        children: const [
          SizedBox(width: 48, height: 48, child: Icon(Icons.chevron_left, size: 32, color: kDisabled)),
          Expanded(
            child: Center(
              child: Text(
                'Your moves appear here',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: kMuted),
              ),
            ),
          ),
          SizedBox(width: 48, height: 48, child: Icon(Icons.chevron_right, size: 32, color: kDisabled)),
        ],
      ),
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
          PopupMenuButton<String>(
            tooltip: 'Position options',
            onSelected: (v) async {
              if (v == 'copy_fen') {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: _fen));
                if (!mounted) return;
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('FEN copied'), persist: false));
              } else if (v == 'share_fen') {
                await SharePlus.instance.share(ShareParams(text: _fen));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'copy_fen', child: Text('Copy FEN')),
              PopupMenuItem(value: 'share_fen', child: Text('Share FEN')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (_, c) {
            final wide = c.maxWidth > c.maxHeight;
            final coach = Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Semantics(liveRegion: true, child: bubble),
            );
            final strip = _moveStrip();
            final buttonRow = Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
              child: Row(
                children: [
                  _tb(
                    _showBest ? 'Hide best' : 'Show best',
                    _showBest ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    () => setState(() => _showBest = !_showBest),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: GreenButton('Play best', onPressed: best == null ? null : () => _playBest(best))),
                ],
              ),
            );
            if (wide) {
              final size = math.max(100.0, math.min(c.maxHeight - 8, c.maxWidth * 0.55 - kEvalBarWidth));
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
                    arrows: _showBest && best != null ? [best] : const [],
                    selected: _selected,
                    onTap: over ? null : _tapSquare,
                    onMove: over ? null : _userMove,
                    onSwipe: (d) => _goTo(_idx + d),
                  ),
                ],
              );
              final bubbleH = math.min(112.0, math.max(64.0, c.maxHeight - 176.0));
              return Row(
                children: [
                  SizedBox(width: size + kEvalBarWidth, child: Center(child: board)),
                  Expanded(
                    child: Column(
                      children: [
                        SizedBox(height: bubbleH, child: coach),
                        strip,
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _bestLineBar(pos, over),
                        ),
                        const Spacer(),
                        buttonRow,
                      ],
                    ),
                  ),
                ],
              );
            }
            // Portrait: shrink bubble first (112 -> 76), then board, so controls always stay visible.
            const maxBubble = 112.0;
            const minBubble = 76.0;
            final stripH = math.max(48.0, MediaQuery.textScalerOf(context).scale(16.0) * 1.5 + 14.0);
            const bestGap = 4.0;
            const bestH = 44.0;
            const buttonRowH = 72.0; // 4 top + 56 button + 4 shadow + 8 bottom
            final chrome = stripH + bestGap + bestH + buttonRowH;
            final preferredSize = math.min(c.maxWidth - kEvalBarWidth - 16, c.maxHeight * 0.55);
            final available = math.max(0.0, c.maxHeight - chrome);
            final deficit = math.max(0.0, maxBubble + preferredSize - available);
            final shrinkBubble = math.min(deficit, maxBubble - minBubble);
            final bubbleH = maxBubble - shrinkBubble;
            final size = math.max(100.0, preferredSize - (deficit - shrinkBubble));
            final free = math.max(0.0, available - bubbleH - size);
            final topBalance = free > 160 ? (free - 160) * 0.35 : 0.0;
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
                  arrows: _showBest && best != null ? [best] : const [],
                  selected: _selected,
                  onTap: over ? null : _tapSquare,
                  onMove: over ? null : _userMove,
                  onSwipe: (d) => _goTo(_idx + d),
                ),
              ],
            );
            return Column(
              children: [
                if (topBalance > 0) SizedBox(height: topBalance),
                SizedBox(height: bubbleH, child: coach),
                Center(child: board),
                strip,
                const SizedBox(height: bestGap),
                Center(child: _bestLineBar(pos, over, width: size + kEvalBarWidth)),
                const Spacer(),
                buttonRow,
              ],
            );
          },
        ),
      ),
    );
  }
}
