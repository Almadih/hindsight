import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart' hide Badge;

import '../models.dart';
import '../review_logic.dart';
import '../theme.dart';
import 'badge_icon.dart';

const _stripKeyBadges = {Badge.brilliant, Badge.great, Badge.blunder};

/// Move numbers for a line starting at [fen]: "19... Rxg2+ 20. Kxg2 Ne5".
List<String> numberedMoves(String fen, List<String> sans) {
  final parts = fen.split(' ');
  var n = int.tryParse(parts.elementAtOrNull(5) ?? '') ?? 1;
  var white = parts[1] == 'w';
  final out = <String>[];
  for (var i = 0; i < sans.length; i++) {
    out.add(
      white
          ? '$n. ${sans[i]}'
          : i == 0
          ? '$n... ${sans[i]}'
          : sans[i],
    );
    if (!white) n++;
    white = !white;
  }
  return out;
}

/// Horizontal move strip for stepping through the game.
class GameMoveStrip extends StatelessWidget {
  const GameMoveStrip({
    super.key,
    required this.startFen,
    required this.moves,
    required this.ply,
    required this.currentKey,
    required this.onSelect,
  });

  final String startFen;
  final List<ReviewMove> moves;
  final int ply;
  final GlobalKey currentKey;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    var n = int.tryParse(startFen.split(' ').elementAtOrNull(5) ?? '') ?? 1;
    final items = <Widget>[];
    for (var i = 0; i < moves.length; i++) {
      final m = moves[i];
      if (m.color == Side.white || i == 0) {
        items.add(
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 6),
            child: Text(
              m.color == Side.white ? '$n.' : '$n...',
              style: const TextStyle(fontSize: 14, color: kMuted),
            ),
          ),
        );
      }
      final num = m.color == Side.white ? '$n.' : '$n…';
      if (m.color == Side.black) n++;
      final cur = i + 1 == ply;
      final isKey = _stripKeyBadges.contains(m.badge);
      final text = Text(
        m.san,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: isKey
              ? badgeMeta[m.badge]!.color
              : cur
              ? Colors.white
              : kMuted,
        ),
      );
      items.add(
        Semantics(
          button: true,
          selected: cur,
          label: '$num ${m.san}, ${badgeMeta[m.badge]!.label}',
          excludeSemantics: true,
          child: InkWell(
            key: cur ? currentKey : null,
            onTap: () => onSelect(i + 1),
            child: Container(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 48),
              alignment: Alignment.center,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: cur
                  ? const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: kMuted, width: 3),
                      ),
                    )
                  : null,
              child: isKey
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        text,
                        const SizedBox(width: 3),
                        BadgeIcon(m.badge, size: 14),
                      ],
                    )
                  : text,
            ),
          ),
        ),
      );
    }
    return Row(
      children: [
        IconButton(
          iconSize: 36,
          tooltip: 'Previous move',
          onPressed: ply > 0 ? () => onSelect(ply - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: items),
          ),
        ),
        IconButton(
          iconSize: 36,
          tooltip: 'Next move',
          onPressed: ply < moves.length ? () => onSelect(ply + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

/// Horizontal move strip for stepping through an engine follow-up line.
class LineMoveStrip extends StatefulWidget {
  const LineMoveStrip({
    super.key,
    required this.startFen,
    required this.sans,
    required this.index,
    required this.onStep,
  });

  final String startFen;
  final List<String> sans;
  final int index;
  final ValueChanged<int> onStep;

  @override
  State<LineMoveStrip> createState() => _LineMoveStripState();
}

class _LineMoveStripState extends State<LineMoveStrip> {
  final _scroll = ScrollController();
  final _curKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _scheduleScroll();
  }

  @override
  void didUpdateWidget(LineMoveStrip old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index || old.startFen != widget.startFen || !listEquals(old.sans, widget.sans)) {
      _scheduleScroll();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  void _scrollToCurrent() {
    if (!mounted || !_scroll.hasClients) return;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    if (widget.index == 0) {
      if (duration == Duration.zero) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(0, duration: duration, curve: Curves.ease);
      }
      return;
    }
    final ro = _curKey.currentContext?.findRenderObject();
    if (ro != null) {
      _scroll.position.ensureVisible(ro, alignment: 0.5, duration: duration);
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = numberedMoves(widget.startFen, widget.sans);
    return Row(
      children: [
        IconButton(
          iconSize: 32,
          tooltip: 'Previous move',
          onPressed: widget.index > 0 ? () => widget.onStep(widget.index - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Semantics(
                    button: true,
                    selected: i + 1 == widget.index,
                    label: labels[i],
                    excludeSemantics: true,
                    child: InkWell(
                      key: i + 1 == widget.index ? _curKey : null,
                      onTap: () => widget.onStep(i + 1),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 48),
                        alignment: Alignment.center,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: i + 1 == widget.index ? kMoveCurrent : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: i < widget.index ? Colors.white : kMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          iconSize: 32,
          tooltip: 'Next move',
          onPressed: widget.index < widget.sans.length ? () => widget.onStep(widget.index + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}
