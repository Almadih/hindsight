import 'package:flutter/semantics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../position_history.dart';
import '../review_logic.dart';
import '../theme.dart';
import '../widgets/board.dart';
import '../widgets/move_strips.dart';
import 'position_play.dart';

const _miniBoardSize = 88.0;
const _maxContentWidth = 640.0;

/// Whose move it is, or how the game ended, in the position the thumbnail shows.
String _stateLabel(String fen) {
  final pos = positionOf(fen)!;
  if (pos.isCheckmate) return 'Checkmate';
  if (pos.isStalemate) return 'Stalemate';
  if (pos.isInsufficientMaterial) return 'Draw';
  return fen.split(' ')[1] == 'b' ? 'Black to move' : 'White to move';
}

/// List of previously analyzed positions saved on this device.
class PositionHistoryScreen extends StatefulWidget {
  const PositionHistoryScreen({super.key, this.eval});

  /// Optional engine override passed through to [PositionPlayScreen] (used in tests).
  final Future<PositionEval> Function(String fen)? eval;

  @override
  State<PositionHistoryScreen> createState() => _PositionHistoryScreenState();
}

class _PositionHistoryScreenState extends State<PositionHistoryScreen> {
  late List<SavedPosition> _items = loadPositions();
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    if (mounted) setState(() => _items = loadPositions());
  }

  bool _matchesQuery(SavedPosition entry, String q) {
    if (q.isEmpty) return true;
    final stateLabel = _stateLabel(entry.finalFen).toLowerCase();
    final movesText = (entry.sans.isEmpty ? 'No moves played' : numberedMoves(entry.fen, entry.sans).join(' ')).toLowerCase();
    final dateText = formatPositionDate(entry.time).toLowerCase();
    return entry.fen.toLowerCase().contains(q) ||
        entry.finalFen.toLowerCase().contains(q) ||
        stateLabel.contains(q) ||
        movesText.contains(q) ||
        dateText.contains(q);
  }

  // A SnackBar outlives this screen; clear queued ones and drop the current one at once.
  void _dismissUndo() => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..removeCurrentSnackBar();

  Future<void> _open(SavedPosition entry) async {
    _dismissUndo();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PositionPlayScreen(
          fen: entry.fen,
          initialMoves: entry.moves,
          eval: widget.eval,
        ),
      ),
    );
    _reload();
  }

  void _delete(SavedPosition entry) {
    deletePosition(entry);
    _reload();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Position deleted'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              restorePosition(entry);
              _reload();
            },
          ),
        ),
      );
  }

  Future<void> _showItemMenu(SavedPosition entry) async {
    final action = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(_stateLabel(entry.finalFen)),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, 'delete'),
            child: const SizedBox(
              height: 48,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, color: kDanger),
                    SizedBox(width: 12),
                    Text('Delete', style: TextStyle(fontSize: 16, color: kDanger)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (action == 'delete' && mounted) _delete(entry);
  }

  Future<void> _confirmClearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Clear position history?'),
        content: const Text('All saved positions on this phone will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Clear all', style: TextStyle(color: kDanger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _dismissUndo();
    await clearPositions();
    _reload();
  }

  Widget _empty() => const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history, size: 48, color: kMuted),
              SizedBox(height: 12),
              Text(
                'No positions yet',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              SizedBox(height: 6),
              Text(
                'Positions you analyze are saved here on your phone.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: kMuted),
              ),
            ],
          ),
        ),
      );

  Widget _row(SavedPosition entry) {
    final stateLabel = _stateLabel(entry.finalFen);
    final movesText = entry.sans.isEmpty ? 'No moves played' : numberedMoves(entry.fen, entry.sans).join(' ');
    final dateText = formatPositionDate(entry.time);
    final semLabel = '$stateLabel. $movesText. $dateText';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Dismissible(
        key: ValueKey('${entry.fen}|${entry.moves.join(',')}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(color: kDanger, borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.delete_outline, color: Colors.white),
        ),
        onDismissed: (_) => _delete(entry),
        child: Semantics(
          button: true,
          label: semLabel,
          excludeSemantics: true,
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Delete'): () => _delete(entry),
          },
          onTap: () => _open(entry),
          child: Material(
            color: kCard,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _open(entry),
              onLongPress: () => _showItemMenu(entry),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: _MiniBoard(
                        fen: entry.finalFen,
                        size: _miniBoardSize,
                        flipped: entry.blackToMove,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            movesText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.3,
                              color: entry.sans.isEmpty ? kMuted : kLight,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            dateText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: kMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final visible = q.isEmpty ? _items : [for (final e in _items) if (_matchesQuery(e, q)) e];
    final showSearch = _items.length >= 2 || _query.isNotEmpty;
    return PopScope(
      onPopInvokedWithResult: (_, _) => _dismissUndo(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Position history'),
          actions: [
            if (_items.isNotEmpty)
              TextButton(
                onPressed: _confirmClearAll,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Clear all'),
              ),
          ],
        ),
        body: SafeArea(
          child: _items.isEmpty
              ? _empty()
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                    child: Column(
                      children: [
                        if (showSearch)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: TextField(
                              controller: _search,
                              onChanged: (v) => setState(() => _query = v),
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                hintText: 'Filter by move, label, or FEN',
                                prefixIcon: const Icon(Icons.search, size: 20),
                                suffixIcon: _query.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Clear filter',
                                        icon: const Icon(Icons.close, size: 18),
                                        onPressed: () {
                                          _search.clear();
                                          setState(() => _query = '');
                                        },
                                      ),
                                filled: true,
                                fillColor: kCard,
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: visible.isEmpty
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text(
                                      'No matching positions',
                                      style: TextStyle(fontSize: 15, color: kMuted),
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: visible.length,
                                  itemBuilder: (_, i) => _row(visible[i]),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Lightweight static board for history thumbnails (no 64 semantics nodes, animations, or coordinates).
class _MiniBoard extends StatelessWidget {
  const _MiniBoard({required this.fen, required this.size, required this.flipped});
  final String fen;
  final double size;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    final s = size / 8;
    final pieces = parsePieces(fen);
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            children: [
              CustomPaint(size: Size.square(size), painter: const _MiniSquaresPainter()),
              for (final e in pieces.entries)
                Positioned(
                  left: (flipped ? 7 - e.key % 8 : e.key % 8) * s,
                  top: (flipped ? e.key ~/ 8 : 7 - e.key ~/ 8) * s,
                  width: s,
                  height: s,
                  child: SvgPicture.asset('assets/pieces/${e.value}.svg'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniSquaresPainter extends CustomPainter {
  const _MiniSquaresPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 8;
    final light = Paint()..color = kBoardLight;
    final dark = Paint()..color = kBoardDark;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), (x + y) % 2 == 0 ? light : dark);
      }
    }
  }

  @override
  bool shouldRepaint(_MiniSquaresPainter old) => false;
}
