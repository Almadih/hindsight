import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../prefs.dart' as prefs;
import '../review_logic.dart';
import '../theme.dart';
import '../widgets/accuracy_ring.dart';
import '../widgets/badge_icon.dart';
import '../widgets/eval_graph.dart';
import '../widgets/green_button.dart';
import '../widgets/review_menu.dart';
import 'player.dart';
import 'review_moves.dart';

class ReviewSummaryScreen extends StatefulWidget {
  /// [shared]: the review came from the shared store, not this phone's engine. [linkable]: stored, so a link opens it.
  const ReviewSummaryScreen({
    super.key,
    required this.report,
    required this.startFen,
    this.shared = true,
    this.linkable = true,
  });
  final Report report;
  final String startFen;
  final bool shared, linkable;

  @override
  State<ReviewSummaryScreen> createState() => _ReviewSummaryScreenState();
}

class _ReviewSummaryScreenState extends State<ReviewSummaryScreen> {
  static const _tabular = [FontFeature.tabularFigures()];
  static const _cardBorder = Color(0xFF47443F);
  static const _line = Color(0xFF3D3A35);
  static const _valCol = 52.0, _iconCol = 32.0;

  int _tab = 0;

  void _open(BuildContext context, int ply) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ReviewMovesScreen(
        report: widget.report,
        startFen: widget.startFen,
        initialPly: ply,
        linkable: widget.linkable,
      ),
    ),
  );

  Widget _card(Widget child, {EdgeInsets padding = const EdgeInsets.all(12)}) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: kCard,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _cardBorder),
    ),
    child: child,
  );

  Widget _swatch(bool light) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(2.5),
      color: light ? kEvalWhite : kInk,
      border: Border.all(color: light ? const Color(0xFFC8C4BC) : const Color(0xFF6E6A63)),
    ),
  );

  Widget _eloBox(String text, bool light) => Container(
    width: 76,
    height: 30,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      color: light ? kEvalWhite : kInk,
      border: light ? null : Border.all(color: _cardBorder),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          fontFeatures: _tabular,
          color: light ? kInk : Colors.white,
        ),
      ),
    ),
  );

  Widget _playerColumn(
    Side s,
    Map<Side, String> names,
    Side? me,
    String? platform,
    String? result,
  ) {
    final isWinner = (s == Side.white && result == '1-0') || (s == Side.black && result == '0-1');
    return Semantics(
      button: platform != null,
      label: platform == null ? null : "Open ${names[s]}'s player page",
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        // Player pages need a known platform; pasted PGNs from elsewhere have none.
        onTap: platform == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PlayerScreen(platform: platform, username: names[s]!),
                ),
              ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _swatch(s == Side.white),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      names[s]!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        decoration: platform == null ? null : TextDecoration.underline,
                        decorationColor: Colors.white30,
                      ),
                    ),
                  ),
                ],
              ),
              if (me != null)
                me == s
                    ? const Text('you', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kGreen))
                    : const ExcludeSemantics(
                        child: Opacity(
                          opacity: 0,
                          child: Text('you', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
              const SizedBox(height: 6),
              AccuracyRing(
                value: widget.report.accuracy[s],
                light: s == Side.white,
                size: 58,
                winner: isWinner,
                trackColor: kInk,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scoreboard(
    Map<Side, String> names,
    Side? me,
    String? platform,
    String? result,
    ({String url, String label})? origin,
  ) {
    final opening = widget.report.opening;
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: widget.shared ? kMuted : kGreen),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            widget.shared ? 'Shared review' : 'Analyzed on this phone',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: kMuted),
          ),
        ),
      ],
    );
    final compactStatus = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: widget.shared ? kMuted : kGreen),
        const SizedBox(width: 5),
        Text(
          widget.shared ? 'Shared' : 'On device',
          style: const TextStyle(fontSize: 12, color: kMuted),
        ),
      ],
    );
    Widget? link;
    if (origin != null) {
      link = InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () async {
          var ok = false;
          try {
            ok = await launchUrl(Uri.parse(origin.url), mode: LaunchMode.externalApplication);
          } catch (_) {}
          if (!ok && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn’t open ${origin.url}')));
          }
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'View on ${origin.label}',
                  style: const TextStyle(fontSize: 12.5, color: kGreen, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.open_in_new, size: 14, color: kGreen),
              ],
            ),
          ),
        ),
      );
    }

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _playerColumn(Side.white, names, me, platform, result)),
              const SizedBox(width: 8),
              const Text('Accuracy', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kMuted)),
              const SizedBox(width: 8),
              Expanded(child: _playerColumn(Side.black, names, me, platform, result)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Center(child: _eloBox(widget.report.elo[Side.white]?.toString() ?? '-', true))),
              const SizedBox(width: 8),
              const Text('Game Rating', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kMuted)),
              const SizedBox(width: 8),
              Expanded(child: Center(child: _eloBox(widget.report.elo[Side.black]?.toString() ?? '-', false))),
            ],
          ),
          const Divider(height: 16, thickness: 1, color: _line),
          if (opening != null && link != null) ...[
            Text(opening, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kMuted)),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(child: status),
                const SizedBox(width: 8),
                link,
              ],
            ),
          ] else if (opening != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    opening,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: kMuted),
                  ),
                ),
                const SizedBox(width: 8),
                compactStatus,
              ],
            )
          else
            Row(
              children: [
                Expanded(child: status),
                if (link != null) ...[const SizedBox(width: 8), link],
              ],
            ),
        ],
      ),
    );
  }

  Widget _tabButton(int index, String label, {int? count}) {
    final active = _tab == index;
    return Expanded(
      child: Semantics(
        selected: active,
        button: true,
        child: Material(
          color: active ? kRaisedDark : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => setState(() => _tab = index),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                          color: active ? Colors.white : kMuted,
                        ),
                      ),
                    ),
                    if (count != null)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: kGreen.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: _tabular,
                            color: kGreen,
                          ),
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

  Widget _segmentedTabs(int momentCount) => Container(
    decoration: BoxDecoration(color: kInk, borderRadius: BorderRadius.circular(10)),
    padding: const EdgeInsets.all(3),
    child: Row(
      children: [
        _tabButton(0, 'Breakdown'),
        _tabButton(1, 'Key moments', count: momentCount),
      ],
    ),
  );

  Widget _statRow(
    Widget left,
    Widget w,
    Widget mid,
    Widget b, {
    double pad = 3.5,
    bool stretch = false,
  }) {
    final row = Row(
      crossAxisAlignment: stretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
      children: [
        Expanded(child: stretch ? Align(alignment: Alignment.centerLeft, child: left) : left),
        SizedBox(width: _valCol, child: stretch ? w : Center(child: w)),
        SizedBox(width: _iconCol, child: Center(child: mid)),
        SizedBox(width: _valCol, child: stretch ? b : Center(child: b)),
      ],
    );
    final body = stretch ? IntrinsicHeight(child: row) : row;
    return pad == 0 ? body : Padding(padding: EdgeInsets.symmetric(vertical: pad), child: body);
  }

  int? _firstPly(Side s, Badge b) {
    for (final m in widget.report.moves) {
      if (m.color == s && m.badge == b) return m.ply;
    }
    return null;
  }

  Widget _count(BuildContext context, Side s, int n, Badge b) {
    final meta = badgeMeta[b]!;
    final cell = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Center(
        child: Text(
          '$n',
          style: TextStyle(
            fontSize: n > 0 ? 16.5 : 15,
            fontWeight: n > 0 ? FontWeight.w800 : FontWeight.w600,
            fontFeatures: _tabular,
            color: n > 0 ? meta.color : kMuted,
          ),
        ),
      ),
    );
    final ply = n > 0 ? _firstPly(s, b) : null;
    if (ply == null) return cell;
    final side = s == Side.white ? 'White' : 'Black';
    return Semantics(
      button: true,
      label: '$side, $n ${meta.label}, open the first one',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => _open(context, ply),
          child: cell,
        ),
      ),
    );
  }

  Widget _breakdownCard() {
    Widget phaseRow(String label, Phase p) {
      Widget icon(Side s) {
        final a = widget.report.phaseAccuracy[s]?[p];
        // Padding grows the touch target; the row drops its own, so its height is unchanged.
        const hit = EdgeInsets.symmetric(horizontal: 16, vertical: 3.5);
        if (a == null) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 3.5),
            child: Text('–', style: TextStyle(fontSize: 14, color: kMuted)),
          );
        }
        return Tooltip(
          message: '${a.round()}%',
          triggerMode: TooltipTriggerMode.tap,
          preferBelow: false,
          showDuration: const Duration(seconds: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: kInk,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: _cardBorder),
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            fontFeatures: _tabular,
            color: kEvalWhite,
          ),
          // Transparent fill so taps on the padding count, not only on the icon.
          child: ColoredBox(
            color: Colors.transparent,
            child: Padding(padding: hit, child: BadgeIcon(phaseBadge(a), size: 20)),
          ),
        );
      }

      return _statRow(
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFFC7C3BC)),
        ),
        icon(Side.white),
        const SizedBox(),
        icon(Side.black),
        pad: 0,
      );
    }

    return _card(
      Column(
        children: [
          _statRow(
            const Text('Moves', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kMuted)),
            _swatch(true),
            const SizedBox(),
            _swatch(false),
            pad: 2,
          ),
          const Divider(height: 12, thickness: 1, color: _line),
          for (final b in badgeOrder)
            () {
              final w = widget.report.counts[Side.white]?[b] ?? 0;
              final k = widget.report.counts[Side.black]?[b] ?? 0;
              final row = _statRow(
                Text(
                  badgeMeta[b]!.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
                ),
                _count(context, Side.white, w, b),
                BadgeIcon(b, size: 20),
                _count(context, Side.black, k, b),
                pad: 0,
                stretch: true,
              );
              return w == 0 && k == 0 ? Opacity(opacity: 0.48, child: row) : row;
            }(),
          const Divider(height: 16, thickness: 1, color: _line),
          phaseRow('Opening', Phase.opening),
          phaseRow('Middlegame', Phase.middlegame),
          phaseRow('Endgame', Phase.endgame),
        ],
      ),
    );
  }

  Widget _coachTakeaway(String text) => _card(
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CircleAvatar(
          radius: 16,
          backgroundColor: kCoach,
          child: Icon(Icons.face, size: 20, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: Colors.white),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final h = widget.report.headers;
    final white = h['White'] ?? 'White', black = h['Black'] ?? 'Black';
    final names = {Side.white: white, Side.black: black};
    final result = h['Result'];
    final me = mySide(h, prefs.myUsernames);
    final platform = platformOf(h);
    final origin = originalGameUrl(h);
    final (:moments, mine: _) = decidingMoments(widget.report.moves, me);
    final takeawayText = takeaway(widget.report, names, me);
    final pcts = [
      whiteWinPct(widget.report.start),
      for (final m in widget.report.moves) whiteWinPct(m),
    ];
    final badges = [for (final m in widget.report.moves) m.badge];
    final you = me == null ? null : names[me];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game Review'),
        actions: [ReviewMenu(report: widget.report, linkable: widget.linkable)],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth > c.maxHeight || c.maxWidth > 720;
            const pad = EdgeInsets.fromLTRB(16, 8, 16, 16);
            return Column(
              children: [
                Expanded(
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ListView(
                                padding: pad,
                                children: [
                                  _scoreboard(names, me, platform, result, origin),
                                  const SizedBox(height: 10),
                                  EvalGraph(pcts: pcts, badges: badges, height: 68, onTap: (p) => _open(context, p)),
                                  const SizedBox(height: 12),
                                  _coachTakeaway(takeawayText),
                                  if (moments.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    for (final m in moments) _moment(context, m, you),
                                  ],
                                ],
                              ),
                            ),
                            Expanded(
                              child: ListView(
                                padding: pad,
                                children: [_breakdownCard()],
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          padding: pad,
                          children: [
                            _scoreboard(names, me, platform, result, origin),
                            const SizedBox(height: 8),
                            EvalGraph(pcts: pcts, badges: badges, height: 56, onTap: (p) => _open(context, p)),
                            if (moments.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _segmentedTabs(moments.length),
                              const SizedBox(height: 8),
                              _tab == 0
                                  ? _breakdownCard()
                                  : Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        _coachTakeaway(takeawayText),
                                        const SizedBox(height: 8),
                                        for (final m in moments) _moment(context, m, you),
                                      ],
                                    ),
                            ] else ...[
                              const SizedBox(height: 8),
                              _breakdownCard(),
                              const SizedBox(height: 10),
                              _coachTakeaway(takeawayText),
                            ],
                          ],
                        ),
                ),
                DecoratedBox(
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: _line))),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    // Like Chess.com, the review starts from the first move; the key-moment rows above jump straight to a moment.
                    child: GreenButton(
                      'Start Review',
                      onPressed: () => _open(context, 0),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// A key moment row: flat Raised surface (only the board casts shadows), badge, verdict line, short note.
  Widget _moment(BuildContext context, ReviewMove m, String? you) {
    final meta = badgeMeta[m.badge]!;
    // The coach note on an error names the answer; the moves screen shows it, the list keeps the plain rule.
    final note =
        (canRetry(m)
            ? null
            : gist(m.coach == null ? null : personalize(m.coach!, you))) ??
        meta.rule;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: _cardBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _open(context, m.ply),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                BadgeIcon(m.badge, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${(m.ply / 2).ceil()}.${m.color == Side.black ? '..' : ''} ${m.san} ',
                            ),
                            TextSpan(
                              text: meta.phrase,
                              style: TextStyle(color: meta.color),
                            ),
                          ],
                        ),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFeatures: _tabular,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          color: kMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, size: 20, color: kMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
