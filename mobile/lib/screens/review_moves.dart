import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' as dc;
import 'package:material_ui/material_ui.dart' hide Badge;

import '../engine.dart' show analyzePositions;
import '../models.dart';
import '../prefs.dart' as prefs;
import '../review_logic.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/coach_bubble.dart';
import '../widgets/eval_bar.dart';
import '../widgets/green_button.dart';
import '../widgets/move_strips.dart';
import '../widgets/player_bar.dart';
import '../widgets/review_menu.dart';
import '../widgets/review_recap.dart';
import '../widgets/sfx.dart';

const _lineStepMs = 700;

enum _Mode { game, line, retry, sideline, end }

class ReviewMovesScreen extends StatefulWidget {
  const ReviewMovesScreen({
    super.key,
    required this.report,
    required this.startFen,
    this.initialPly = 0,
    this.linkable = true,
    this.sidelineEval,
  });
  final Report report;
  final String startFen;
  final int initialPly;
  final bool linkable;
  @visibleForTesting
  final Future<PositionEval> Function(String fen)? sidelineEval;

  @override
  State<ReviewMovesScreen> createState() => _ReviewMovesScreenState();
}

class _ReviewMovesScreenState extends State<ReviewMovesScreen> {
  late int _ply = widget.initialPly.clamp(0, widget.report.moves.length);
  late final Side? _me = mySide(widget.report.headers, prefs.myUsernames);
  late bool _flipped = _me == Side.black;
  late final _moments = decidingMoments(widget.report.moves, _me);
  _Mode _mode = _Mode.game;
  final _solved = <int>{};
  // Engine line (mode line).
  var _lineFens = const <String>[],
      _lineSans = const <String>[],
      _lineUcis = const <String>[];
  int _lineIdx = 0;
  bool _playing = false;
  // Retry (mode retry): the verdict on the last attempt, and the tapped piece.
  ({bool ok, String san, String uci})? _fb;
  String? _selected;
  // Sideline (mode sideline): your own moves off the game, branching at ply _sFrom; fens[0] is the branch position.
  var _sFens = const <String>[], _sSans = const <String>[], _sUcis = const <String>[];
  int _sFrom = 0, _sIdx = 0;
  // Sideline engine results by FEN; searches aren't cancelled (they queue in the warm pool) and late ones stay cached.
  final _evals = <String, PositionEval>{}, _failed = <String>{}, _asked = <String>{};
  Timer? _timer;
  final _curKey = GlobalKey();
  bool? _wasWide;

  List<ReviewMove> get _moves => widget.report.moves;
  List<int> get _momentPlies => [for (final m in _moments.moments) m.ply];
  ReviewMove? get _m => _ply > 0 ? _moves[_ply - 1] : null;
  String get _prevFen => _ply > 1 ? _moves[_ply - 2].fen : widget.startFen;
  WhiteEval get _prevEval => _ply > 1 ? _moves[_ply - 2] : widget.report.start;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _scrollToCurrent() {
    final c = _curKey.currentContext;
    if (c != null)
      Scrollable.ensureVisible(
        c,
        duration: const Duration(milliseconds: 200),
        alignment: 0.5,
      );
  }

  void _toGame() {
    _timer?.cancel();
    _mode = _Mode.game;
    _fb = _selected = null;
    _playing = false;
    _sFens = _sSans = _sUcis = const [];
    _sIdx = 0;
  }

  String get _boardFen => switch (_mode) {
    _Mode.line => _lineFens[_lineIdx],
    _Mode.retry => _retryFen,
    _Mode.sideline => _sFens[_sIdx],
    _ => _m?.fen ?? widget.startFen,
  };

  // Arrows and swipes step within a sideline and leave it before its first move; elsewhere they walk the game.
  void _step(int d) => _mode != _Mode.sideline ? _go(_ply + d) : _sIdx + d < 0 ? _go(_sFrom) : _sideTo(_sIdx + d);

  void _sideTo(int i) {
    final n = i.clamp(0, _sFens.length - 1);
    if (n == _sIdx) return;
    final forward = n > _sIdx;
    setState(() {
      _sIdx = n;
      _selected = null;
    });
    if (forward) playMoveSound(_sSans[n - 1]);
  }

  // Any legal move on the review board: the game's next move steps forward, anything else opens or extends a sideline.
  void _playOnBoard(String from, String to) {
    final inSide = _mode == _Mode.sideline;
    if (!inSide && _mode != _Mode.game) return;
    final pos = positionOf(_boardFen);
    if (pos == null) return;
    final f = dc.Square.fromName(from), t = dc.Square.fromName(to);
    final promo = pos.board.roleAt(f) == dc.Role.pawn && (to.endsWith('8') || to.endsWith('1'));
    // shortcut: always queen, add a picker if asked
    final norm = pos.normalizeMove(dc.NormalMove(from: f, to: t, promotion: promo ? dc.Role.queen : null));
    if (!pos.isLegal(norm)) return;
    final (next, san) = pos.makeSan(norm);
    final uci = standardUci(pos, norm);
    final base = inSide ? _sFrom : _ply;
    if (uci == _moves.elementAtOrNull(base)?.uci && (!inSide || _sIdx == 0)) return _go(base + 1);
    setState(() {
      _selected = null;
      if (!inSide) {
        _mode = _Mode.sideline;
        _sFrom = _ply;
        _sFens = [pos.fen, next.fen];
        _sSans = [san];
        _sUcis = [uci];
        _sIdx = 1;
      } else if (_sUcis.elementAtOrNull(_sIdx) == uci) {
        _sIdx++;
      } else {
        _sFens = [..._sFens.take(_sIdx + 1), next.fen];
        _sSans = [..._sSans.take(_sIdx), san];
        _sUcis = [..._sUcis.take(_sIdx), uci];
        _sIdx++;
      }
    });
    playMoveSound(san);
    for (final fen in _sFens) {
      if (_asked.add(fen)) _judge(fen);
    }
  }

  Future<void> _judge(String fen) async {
    try {
      final ev = widget.sidelineEval != null
          ? await widget.sidelineEval!(fen)
          : (await analyzePositions([fen], depth: 14, multiPv: 1)).first;
      if (mounted) setState(() => _evals[fen] = ev);
    } catch (_) {
      if (mounted) setState(() => _failed.add(fen));
    }
  }

  /// The engine's take on the sideline move just played; null while it is still thinking.
  ({Badge badge, String? best, String? bestUci, WhiteEval ev})? get _verdict {
    if (_mode != _Mode.sideline || _sIdx == 0) return null;
    final prev = _sFens[_sIdx - 1], before = _evals[prev], after = _evals[_sFens[_sIdx]];
    if (before == null || after == null) return null;
    final played = _sUcis[_sIdx - 1];
    final badge = sidelineBadge(before, after, played);
    final bestUci = before.lines.firstOrNull?.uci;
    final showBest = badge != Badge.best && bestUci != null && bestUci != played;
    return (
      badge: badge,
      best: showBest ? uciToSan(prev, bestUci) : null,
      bestUci: showBest ? bestUci : null,
      ev: whiteEvalOf(after),
    );
  }

  // Any navigation leaves a line, retry or the recap and returns to the game.
  void _go(int p) {
    if (p < 0 || p > _moves.length) return;
    final forward = p > _ply;
    setState(() {
      _toGame();
      _ply = p;
    });
    if (forward) playMoveSound(_moves[p - 1].san);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  int? get _nextMoment => _mode == _Mode.end
      ? null
      : _momentPlies.where((p) => p > _ply).firstOrNull;
  int? get _prevMoment => _mode == _Mode.end
      ? _momentPlies.lastOrNull
      : _momentPlies.where((p) => p < _ply).lastOrNull;
  void _finish() => setState(() {
    _toGame();
    _mode = _Mode.end;
  });

  void _followUp() {
    final m = _m;
    if (m == null) return;
    // After a best move show what comes next from it; otherwise replay the better move from before it.
    final playedBest = m.bestUci == m.uci;
    final pv = playedBest ? m.bestPv.skip(1).toList() : m.bestPv;
    final still = MediaQuery.disableAnimationsOf(context);
    final line = followUpLine(playedBest ? m.fen : _prevFen, pv);
    setState(() {
      _toGame();
      _mode = _Mode.line;
      _lineFens = line.fens;
      _lineSans = line.sans;
      _lineUcis = pv.take(line.sans.length).toList();
      _lineIdx = 0;
      _playing = !still;
    });
    if (still) return;
    _timer = Timer.periodic(const Duration(milliseconds: _lineStepMs), (t) {
      if (!mounted || !_playing || _lineIdx >= _lineSans.length)
        return t.cancel();
      setState(() => _lineIdx++);
      playMoveSound(_lineSans[_lineIdx - 1]);
    });
  }

  void _lineStep(int i) {
    final n = i.clamp(0, _lineSans.length), forward = n > _lineIdx;
    _timer?.cancel();
    setState(() {
      _lineIdx = n;
      _playing = false;
    });
    if (forward) playMoveSound(_lineSans[n - 1]);
  }

  void _retry() => setState(() {
    _toGame();
    _mode = _Mode.retry;
  });

  // Returns after judging a drag or a tap-move; illegal moves just snap back.
  void _tryMove(String from, String to) {
    final m = _m;
    final fen = _retryFen;
    if (m == null || _mode != _Mode.retry || (_fb?.ok ?? false)) return;
    final pos = positionOf(fen);
    if (pos == null) return;
    final f = dc.Square.fromName(from), t = dc.Square.fromName(to);
    final best = m.bestUci;
    final promo =
        pos.board.roleAt(f) == dc.Role.pawn &&
        (to.endsWith('8') || to.endsWith('1'));
    final role = promo
        ? (best != null && best.startsWith('$from$to') && best.length == 5
              ? dc.Role.fromChar(best[4])
              : dc.Role.queen)
        : null;
    final mv = dc.NormalMove(from: f, to: t, promotion: role);
    final norm = pos.normalizeMove(
      mv,
    ); // standard castling notation -> king takes rook
    if (!pos.isLegal(norm)) return;
    final (_, san) = pos.makeSan(norm);
    final uci = standardUci(pos, norm);
    final ok = isGoodRetry(m, uci);
    setState(() {
      _selected = null;
      if (ok) _solved.add(_ply);
      _fb = (ok: ok, san: san, uci: uci);
    });
    playMoveSound(san);
  }

  // The retry board: the position before the move, or the solved position after the good move.
  String get _retryFen {
    final fb = _fb;
    if (fb == null || !fb.ok) return _prevFen;
    final pos = positionOf(_prevFen)!;
    return pos.play(pos.normalizeMove(dc.NormalMove.fromUci(fb.uci))).fen;
  }

  bool get _canPlay => _mode == _Mode.game || _mode == _Mode.sideline || (_mode == _Mode.retry && !(_fb?.ok ?? false));

  // Tap-to-move: tap your piece, then its destination.
  void _tapSquare(String sq) {
    final pos = _canPlay ? positionOf(_boardFen) : null;
    if (pos == null) return;
    final mine = pos.board.sideAt(dc.Square.fromName(sq)) == pos.turn;
    final from = _selected;
    if (from != null && !mine) {
      setState(() => _selected = null);
      _mode == _Mode.retry ? _tryMove(from, sq) : _playOnBoard(from, sq);
    } else {
      setState(() => _selected = mine ? sq : null);
    }
  }

  Widget _tb(String label, IconData icon, VoidCallback? onTap) {
    final c = onTap == null ? kDisabled : kMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: c),
            Text(label, style: TextStyle(fontSize: 12, color: c)),
          ],
        ),
      ),
    );
  }

  /// The coach text for the current state, plus the buttons under it.
  (Widget, List<Widget>, (String, VoidCallback)?) _card() {
    final keys = [
      _tb(
        'Prev key',
        Icons.skip_previous,
        _prevMoment == null ? null : () => _go(_prevMoment!),
      ),
      _tb(
        'Next key',
        Icons.skip_next,
        _nextMoment == null ? null : () => _go(_nextMoment!),
      ),
    ];
    if (_mode == _Mode.sideline) {
      final v = _verdict;
      final played = _sIdx > 0 ? _sSans[_sIdx - 1] : null;
      const head = 'Sideline · not the game moves';
      final body = v?.best != null ? '$head\nBest was ${v!.best}' : head;
      return (
        v == null
            ? CoachBubble(
                fill: true,
                text: played == null
                    ? head
                    : '$head\n${_failed.contains(_sFens[_sIdx - 1]) || _failed.contains(_sFens[_sIdx]) ? '$played: engine unavailable' : 'Thinking…'}',
              )
            : CoachBubble(fill: true, text: body, badge: v.badge, title: '$played ${badgeMeta[v.badge]!.phrase}', eval: formatEval(v.ev)),
        [_tb('Next', Icons.chevron_right, _sIdx < _sFens.length - 1 ? () => _step(1) : null)],
        ('Back to game', () => setState(_toGame)),
      );
    }
    final m = _m;
    if (m == null)
      return (
        const CoachBubble(fill: true, text: 'Let’s go through the game move by move.'),
        keys,
        null,
      );
    final meta = badgeMeta[m.badge]!;
    final side = m.color == Side.white ? 'White' : 'Black';
    final solved = _solved.contains(_ply);

    if (_mode == _Mode.retry) {
      final fb = _fb;
      final head = fb == null
          ? 'Find a better move for $side'
          : fb.ok
          ? 'Nice! ${fb.san} works.'
          : '${fb.san} isn’t it. Try again.';
      final sub = fb?.ok ?? false
          ? 'That’s the move the engine wanted.'
          : fb != null
          ? retryHint(m, _prevFen, fb.uci)
          : 'Drag a piece, or tap it and then tap where it should go.';
      return (
        CoachBubble(fill: true, 
          text: fb?.ok ?? false ? sub : '$head\n$sub',
          badge: fb?.ok ?? false ? Badge.best : null,
          title: head,
        ),
        [
          _tb(
            'Back',
            Icons.undo,
            () => setState(() {
              _toGame();
            }),
          ),
          _tb(
            fb?.ok ?? false ? 'Best' : 'Answer',
            Icons.lightbulb_outline,
            _followUp,
          ),
        ],
        fb?.ok ?? false
            ? (
                'Back to game',
                () => setState(() {
                  _toGame();
                }),
              )
            : null,
      );
    }

    if (_mode == _Mode.line) {
      return (
        const CoachBubble(fill: true, text: 'The engine’s line'),
        [
          _tb('Replay', Icons.replay, _followUp),
          _tb('Back', Icons.undo, () => setState(_toGame)),
        ],
        null,
      );
    }

    final bestSan =
        m.bestUci != null &&
            m.bestUci != m.uci &&
            m.badge != Badge.book &&
            m.badge != Badge.best
        ? uciToSan(_prevFen, m.bestUci!)
        : null;
    final bad = canRetry(m);
    final playedBest = m.bestUci == m.uci;
    final hasLine = m.mateWhite != 0 && m.bestPv.length > (playedBest ? 1 : 0);
    final forced = m.badge != Badge.book && isForced(_prevFen);
    // Like Chess.com, errors show the answer (arrow, best move, coach note) at once; Retry is still offered.
    final sub = bestSan != null
        ? 'Best was $bestSan'
        : forced
        ? forcedRule
        : m.badge == Badge.book && widget.report.opening != null
        ? widget.report.opening!
        : meta.rule;
    final i = _momentPlies.indexOf(_ply);
    final you = _me == null
        ? null
        : widget.report.headers[_me == Side.white ? 'White' : 'Black'];
    final text = [
      if (i >= 0) 'Key moment ${i + 1} of ${_momentPlies.length} · ',
      if (solved) 'Solved · ',
      sub,
      if (m.coach != null) '\n${personalize(m.coach!, you)}',
    ].join();
    return (
      CoachBubble(fill: true, 
        text: text,
        badge: m.badge,
        title: '${m.san} ${forced ? forcedPhrase : meta.phrase}',
        eval: formatEval(m),
      ),
      [
        if (m.badge != Badge.book && bad) _tb('Retry', Icons.refresh, _retry),
        if (m.badge != Badge.book && hasLine)
          _tb('Best', Icons.lightbulb_outline, _followUp),
        ...keys,
      ],
      null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final h = widget.report.headers;
    final onGame = _mode == _Mode.game || _mode == _Mode.end;
    final retrying = _mode == _Mode.retry;
    final fen = _boardFen;
    final sideline = _mode == _Mode.sideline;
    final verdict = _verdict;
    final solvedNow = retrying && (_fb?.ok ?? false);
    final showBest =
        onGame &&
        m != null &&
        m.bestUci != null &&
        m.bestUci != m.uci &&
        m.badge != Badge.book &&
        m.badge != Badge.best;
    final (card, left, main) = _mode == _Mode.end
        ? (const SizedBox(), const <Widget>[], null)
        : _card();
    final last = _ply >= _moves.length;
    final top = _flipped ? Side.white : Side.black,
        bottom = _flipped ? Side.black : Side.white;
    final names = {
      Side.white: h['White'] ?? 'White',
      Side.black: h['Black'] ?? 'Black',
    };
    final ratings = {Side.white: h['WhiteElo'], Side.black: h['BlackElo']};
    final material = materialDiff(fen);
    final captured = capturedPieces(fen);
    Widget bar(Side s) => PlayerBar(
      side: s,
      name: names[s]!,
      you: _me == s,
      rating: ratings[s],
      material: material,
      captured: s == Side.white ? captured.white : captured.black,
    );
    final eval = sideline
        ? (_evals[fen] == null ? (m ?? widget.report.start) : whiteEvalOf(_evals[fen]!))
        : onGame ? (m ?? widget.report.start) : _prevEval;
    return PopScope(
      canPop: _mode != _Mode.retry && _mode != _Mode.line && !sideline,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_toGame);
      },
      child: Scaffold(
      appBar: AppBar(
        title: const Text('Review'),
        actions: [
          IconButton(
            tooltip: 'Flip board',
            onPressed: () => setState(() => _flipped = !_flipped),
            icon: const Icon(Icons.swap_vert),
          ),
          IconButton(
            tooltip: 'Summary',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.leaderboard_outlined),
          ),
          ReviewMenu(
            report: widget.report,
            linkable: widget.linkable,
            ply: _ply,
          ),
        ],
      ),
      body: _mode == _Mode.end
          ? ReviewRecap(
              report: widget.report,
              me: _me,
              moments: _moments.moments,
              onJump: _go,
              onSummary: () => Navigator.of(context).pop(),
              onStep: () => _go(_ply + 1),
            )
          : LayoutBuilder(
              builder: (_, c) {
                final wide = c.maxWidth > c.maxHeight;
                // The strip's scroll position resets when the layout flips; bring the current move back.
                if (wide != _wasWide) {
                  _wasWide = wide;
                  WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
                }
                // Wide: board fills the height minus the two player bars (+8 slack); tall tablets: cap so coach, strip and bar still fit.
                final size = wide
                    ? math.max(100.0, math.min(c.maxHeight - 2 * kPlayerBarHeight - 8, c.maxWidth * 0.55 - kEvalBarWidth))
                    : math.min(c.maxWidth - kEvalBarWidth - 16, c.maxHeight * 0.55);
                final coach = Semantics(liveRegion: true, child: card);
                final board = RepaintBoundary(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: size + kEvalBarWidth, child: bar(top)),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            EvalBar(ev: eval, height: size, flipped: _flipped),
                            ChessBoard(
                              fen: fen,
                              size: size,
                              flipped: _flipped,
                              lastMove: _mode == _Mode.line
                                  ? (_lineIdx > 0 ? _lineUcis[_lineIdx - 1] : null)
                                  : sideline
                                  ? (_sIdx > 0 ? _sUcis[_sIdx - 1] : null)
                                  : retrying
                                  ? (solvedNow
                                        ? _fb!.uci
                                        : (_ply > 1 ? _moves[_ply - 2].uci : null))
                                  : m?.uci,
                              badge: onGame
                                  ? m?.badge
                                  : sideline
                                  ? verdict?.badge
                                  : solvedNow
                                  ? Badge.best
                                  : null,
                              // No arrow before the first move: the review hasn't started, so there's nothing to judge yet.
                              arrows: showBest
                                  ? [m.bestUci!]
                                  : sideline && verdict?.bestUci != null
                                      ? [verdict!.bestUci!]
                                      : const [],
                              selected: _selected,
                              onTap: _canPlay ? _tapSquare : null,
                              onMove: !_canPlay ? null : retrying ? _tryMove : _playOnBoard,
                              onSwipe: retrying ? null : _step,
                              dimmed: sideline,
                            ),
                          ],
                        ),
                        SizedBox(width: size + kEvalBarWidth, child: bar(bottom)),
                      ],
                  ),
                );
                final controls = SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      _mode == _Mode.sideline
                          ? LineMoveStrip(startFen: _sFens[0], sans: _sSans, index: _sIdx, onStep: _sideTo)
                          : _mode == _Mode.line
                          ? LineMoveStrip(
                              startFen: _lineFens[0],
                              sans: _lineSans,
                              index: _lineIdx,
                              onStep: _lineStep,
                            )
                          : GameMoveStrip(
                              startFen: widget.startFen,
                              moves: _moves,
                              ply: _ply,
                              currentKey: _curKey,
                              onSelect: _go,
                            ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                        child: Row(
                          children: [
                            ...left,
                            const SizedBox(width: 8),
                            Expanded(
                              child: GreenButton(
                                main?.$1 ?? (last ? 'Finish' : 'Next'),
                                onPressed:
                                    main?.$2 ??
                                    (last ? _finish : () => _go(_ply + 1)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
                final pad = const EdgeInsets.fromLTRB(16, 8, 16, 10);
                if (wide) {
                  return Row(
                    children: [
                      SizedBox(
                        width: size + kEvalBarWidth,
                        child: Center(child: board),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(child: Padding(padding: pad, child: coach)),
                            controls,
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  children: [
                    // Fixed-height coach area (scrolls inside; shrinks on short screens) so the board never resizes.
                    Flexible(
                      child: SizedBox(
                        height: 170,
                        child: Padding(padding: pad, child: coach),
                      ),
                    ),
                    Center(child: board),
                    controls,
                  ],
                );
              },
            ),
    ),
    );
  }
}
