import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../engine.dart';
import '../game.dart';
import '../models.dart';
import '../prefs.dart' as prefs;
import '../review_logic.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/error_retry.dart';
import '../widgets/eval_bar.dart';
import '../widgets/green_button.dart';
import '../widgets/player_bar.dart';
import 'review_summary.dart';

class AnalyzingScreen extends StatefulWidget {
  /// [fresh] re-analyzes privately: the shared cached review is skipped and the result isn't linkable.
  const AnalyzingScreen({super.key, required this.pgn, this.fresh = false});
  final String pgn;
  final bool fresh;

  @override
  State<AnalyzingScreen> createState() => _AnalyzingScreenState();
}

class _AnalyzingScreenState extends State<AnalyzingScreen> {
  List<String> _fens = const [], _sans = const [];
  Map<String, String> _headers = const {};
  int _done = 0;
  int _evIndex = -1;
  PositionEval? _ev; // the furthest evaluated position shown on the live board
  bool _classifying = false, _flipped = false;
  Object? _error;
  Completer<void> _cancel = Completer<void>();

  @override
  void initState() {
    super.initState();
    if (prefs.termsAccepted) _run();
  }

  @override
  void dispose() {
    if (!_cancel.isCompleted) _cancel.complete();
    super.dispose();
  }

  Future<void> _run() async {
    final cancel = _cancel.future;
    try {
      final game = parsePgn(widget.pgn);
      checkBlocked([game.headers['White'], game.headers['Black']]);
      final fens = game.fens;
      final cached = widget.fresh ? null : await cachedReview(game.pgn);
      if (!mounted) return;
      // The stored review can carry other names than this PGN: the hash covers only the moves.
      if (cached != null) checkBlocked([cached.headers['White'], cached.headers['Black']]);
      if (cached != null) return _open(cached, fens[0], shared: true, linkable: true);
      setState(() {
        _fens = fens;
        _sans = game.sans;
        _headers = game.headers;
        _flipped = mySide(game.headers, prefs.myUsernames) == Side.black;
      });
      final evals = await analyzePositions(
        fens,
        depth: prefs.qualityDepth[prefs.quality] ?? 16,
        onPosition: (i, ev) {
          if (mounted) {
            setState(() {
              _done = (_done + 1).clamp(0, _fens.length);
              if (i >= _evIndex && (ev.lines.isNotEmpty || _ev == null)) {
                _evIndex = i;
                _ev = ev;
              }
            });
          }
        },
        cancelled: () => !mounted,
        cancel: cancel,
      );
      if (!mounted) return;
      setState(() => _classifying = true);
      final report = await analyze(game.pgn, evals: evals, fresh: widget.fresh);
      if (mounted) _open(report, fens[0], shared: false, linkable: !widget.fresh);
    } catch (e) {
      // A cancel throws StateError after the screen is gone (!mounted); any other error, e.g. the engine still busy, is shown.
      if (mounted) setState(() => _error = e);
    }
  }

  void _agree() {
    setState(() => prefs.termsAccepted = true);
    _run();
  }

  Future<void> _openTerms() async {
    const url = 'https://hindsight.almadih.dev/terms';
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t open $url')));
  }

  /// Shown once, before the first review: every way to add a game goes through this screen.
  Widget _terms() => Scaffold(
        appBar: AppBar(title: const Text('Before your first review')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Reviews are shared', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              const Text(
                'Anyone can open a reviewed game and see its moves and player names. '
                'Don’t add private information, or anything offensive, hateful, sexual, threatening or illegal. '
                'We remove games that break these rules.',
                style: TextStyle(fontSize: 16, height: 1.4),
              ),
              const SizedBox(height: 12),
              const Text('You can report a game or block a player from the review menu.', style: TextStyle(fontSize: 16, height: 1.4)),
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _openTerms, child: const Text('Read the Terms of Service'))),
              const SizedBox(height: 12),
              const Text('By tapping I agree, you accept the Terms of Service.', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              GreenButton('I agree', onPressed: _agree),
            ]),
          ),
        ),
      );

  void _retry() {
    if (!_cancel.isCompleted) _cancel.complete();
    _cancel = Completer<void>();
    setState(() {
      _error = null;
      _fens = const [];
      _done = 0;
      _evIndex = -1;
      _ev = null;
      _classifying = false;
    });
    _run();
  }

  void _open(Report report, String startFen, {required bool shared, required bool linkable}) => Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => ReviewSummaryScreen(report: report, startFen: startFen, shared: shared, linkable: linkable)));

  /// "After 12. Nf3 the engine wants Bc4 (+0.3)" (port of the readout in AnalysisLive.tsx).
  String _readout() {
    final ev = _ev;
    final best = ev?.lines.firstOrNull?.uci;
    final san = best == null ? null : uciToSan(ev!.fen, best);
    if (san == null || _evIndex < 0) return 'Warming up the engine…';
    final shown = _evIndex;
    final move = shown == 0 ? 'the start' : '${(shown / 2).ceil()}.${shown.isOdd ? '' : '..'} ${_sans[shown - 1]}';
    return 'After $move the engine wants $san (${formatEval(whiteEvalOf(ev!))})';
  }

  @override
  Widget build(BuildContext context) {
    if (!prefs.termsAccepted) return _terms();
    final String text;
    if (_error != null) {
      text = '';
    } else if (_classifying) {
      text = 'Judging every move and writing coach notes…';
    } else if (_fens.isEmpty) {
      text = widget.fresh ? 'Preparing…' : 'Checking for an existing review…';
    } else {
      text = 'Analyzing move ${(_done / 2).ceil()} of ${((_fens.length - 1) / 2).ceil()}';
    }
    final fen = _ev?.fen ?? (_fens.isEmpty ? null : _fens[0]);
    final best = _ev?.lines.firstOrNull?.uci;
    final captured = fen == null ? null : capturedPieces(fen);
    Widget bar(Side s) => PlayerBar(
          side: s,
          name: _headers[s == Side.white ? 'White' : 'Black'] ?? (s == Side.white ? 'White' : 'Black'),
          rating: _headers[s == Side.white ? 'WhiteElo' : 'BlackElo'],
          material: materialDiff(fen!),
          captured: s == Side.white ? captured!.white : captured!.black,
        );
    final (top, bottom) = _flipped ? (Side.white, Side.black) : (Side.black, Side.white);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analyzing'),
        actions: [IconButton(tooltip: 'Flip board', onPressed: () => setState(() => _flipped = !_flipped), icon: const Icon(Icons.swap_vert))],
      ),
      body: SafeArea(
        child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (fen != null && _error == null)
            Expanded(
              child: LayoutBuilder(builder: (_, c) {
                final size = ((c.maxWidth < c.maxHeight - 2 * kPlayerBarHeight ? c.maxWidth : c.maxHeight - 2 * kPlayerBarHeight) - kEvalBarWidth).clamp(80.0, 2000.0);
                return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: size + kEvalBarWidth, child: bar(top)),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      EvalBar(ev: _ev == null ? const WhiteEval(0, null) : whiteEvalOf(_ev!), height: size, flipped: _flipped),
                      ChessBoard(fen: fen, size: size, flipped: _flipped, arrows: [?best]),
                    ]),
                    SizedBox(width: size + kEvalBarWidth, child: bar(bottom)),
                  ]),
                );
              }),
            )
          else
            const Spacer(),
          const SizedBox(height: 16),
          if (_error != null)
            ErrorRetry(error: _error!, onRetry: _error is FormatException ? null : _retry, compact: true)
          else
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (_error != null)
            GreenButton('Choose another game', onPressed: () => Navigator.of(context).pop())
          else
            LinearProgressIndicator(
              semanticsLabel: 'Analysis progress',
              semanticsValue: '$_done of ${_fens.length} positions',
              value: _fens.isEmpty || _classifying ? null : _done / _fens.length,
              color: kGreen,
              backgroundColor: kCard,
            ),
          if (_error == null && _fens.isNotEmpty && !_classifying)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_readout(), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            ),
          if (_error != null || _fens.isEmpty) const Spacer(),
        ]),
      ),
      ),
    );
  }
}
