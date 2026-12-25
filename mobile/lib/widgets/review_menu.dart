import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart' as api;
import '../game.dart';
import '../models.dart';
import '../prefs.dart' as prefs;
import '../review_logic.dart';
import '../screens/analyzing.dart';

const _qualities = {'quick': 'Quick (depth 14)', 'standard': 'Standard (depth 16)', 'deep': 'Deep (depth 18)'};
const _noteReasons = ['Offensive or inappropriate', 'Inaccurate or misleading', 'Other'];
const _contentReasons = ['Offensive or inappropriate', 'Harassment or impersonation', 'Private information', 'Other'];

/// Overflow menu shared by the review screens: share link, private re-analysis, analysis quality.
class ReviewMenu extends StatelessWidget {
  const ReviewMenu({super.key, required this.report, required this.linkable, this.ply = 0});
  final Report report;
  final bool linkable;
  final int ply;

  Future<void> _reanalyze(BuildContext context) async {
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('Run your own analysis? It takes about a minute and counts toward today’s limit.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, re-analyze')),
        ],
      ),
    );
    if (ok != true) return;
    final pgn = reportPgn(report.headers, [for (final m in report.moves) m.san]);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => AnalyzingScreen(pgn: pgn, fresh: true)));
  }

  Future<void> _quality(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Engine depth'),
          children: [
            for (final e in _qualities.entries)
              SimpleDialogOption(
                onPressed: () {
                  prefs.quality = e.key;
                  Navigator.pop(c);
                },
                child: Text(e.value, style: TextStyle(fontWeight: prefs.quality == e.key ? FontWeight.w800 : FontWeight.w400)),
              ),
          ],
        ),
      );

  Future<void> _openOriginal(BuildContext context, String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn’t open $url')));
    }
  }

  /// The named players, by side. A PGN can leave a name out or write it as "?".
  Map<String, String> get _players => {
        for (final side in ['White', 'Black'])
          if ((report.headers[side] ?? '').trim() case final name when name.isNotEmpty && name != '?') side: name,
      };

  Future<T?> _pick<T>(BuildContext context, String title, Map<T, String> options) => showDialog<T>(
        context: context,
        builder: (c) => SimpleDialog(
          title: Text(title),
          children: [
            for (final o in options.entries)
              SimpleDialogOption(onPressed: () => Navigator.pop(c, o.key), child: Text(o.value, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );

  Future<void> _reportNote(BuildContext context) async {
    final reason = await _pick(context, 'Report AI coach note', {for (final r in _noteReasons) r: r});
    if (reason != null && context.mounted) await _send(context, ply, reason);
  }

  Future<void> _reportContent(BuildContext context) async {
    final target = await _pick(context, 'What do you want to report?', {
      'Game': 'This game',
      for (final p in _players.entries) '${p.key} player': '${p.key}: ${p.value}',
    });
    if (target == null || !context.mounted) return;
    final reason = await _pick(context, 'Why are you reporting it?', {for (final r in _contentReasons) r: r});
    // The prefix tells these apart from coach note reports, which share the endpoint.
    if (reason != null && context.mounted) await _send(context, 0, '$target: $reason');
  }

  Future<void> _block(BuildContext context, Map<String, String> players) async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final side = await _pick(context, 'Hide this player’s games on this phone?', {for (final p in players.entries) p.key: 'Block ${p.value}'});
    if (side == null) return;
    final name = players[side]!;
    prefs.blockPlayer(name);
    nav.popUntil((r) => r.isFirst);
    messenger.showSnackBar(SnackBar(
      content: Text('Blocked $name.', maxLines: 2, overflow: TextOverflow.ellipsis),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => prefs.unblockPlayer(name)),
    ));
  }

  Future<void> _send(BuildContext context, int ply, String reason) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.report(report.hash, ply, reason);
      messenger.showSnackBar(const SnackBar(content: Text('Thanks, report submitted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(api.friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final origin = originalGameUrl(report.headers);
    final mine = {for (final u in prefs.myUsernames) u.toLowerCase()};
    final others = {..._players}..removeWhere((_, name) => mine.contains(name.toLowerCase()));
    return PopupMenuButton<String>(
      onSelected: (v) {
        switch (v) {
          case 'open_game':
            if (origin != null) _openOriginal(context, origin.url);
          case 'share':
            SharePlus.instance.share(ShareParams(text: 'https://hindsight.almadih.dev/review?g=${report.hash}&ply=$ply'));
          case 'sound':
            prefs.soundOn = !prefs.soundOn;
          case 'reanalyze':
            _reanalyze(context);
          case 'quality':
            _quality(context);
          case 'report':
            _reportNote(context);
          case 'report_content':
            _reportContent(context);
          case 'block':
            _block(context, others);
        }
      },
      itemBuilder: (_) => [
        if (origin != null) PopupMenuItem(value: 'open_game', child: Text('View on ${origin.label}')),
        if (linkable) const PopupMenuItem(value: 'share', child: Text('Share link')),
        CheckedPopupMenuItem(value: 'sound', checked: prefs.soundOn, child: const Text('Sound')),
        const PopupMenuItem(value: 'reanalyze', child: Text('Re-analyze privately')),
        const PopupMenuItem(value: 'quality', child: Text('Analysis quality')),
        const PopupMenuItem(value: 'report', child: Text('Report AI coach note')),
        const PopupMenuItem(value: 'report_content', child: Text('Report game or player')),
        if (others.isNotEmpty) const PopupMenuItem(value: 'block', child: Text('Block player')),
      ],
    );
  }
}
