import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:hindsight/models.dart';
import 'package:hindsight/review_logic.dart';
import 'package:hindsight/screens/review_moves.dart';
import 'package:hindsight/screens/review_summary.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/badge_icon.dart';
import 'package:hindsight/widgets/board.dart';
import 'package:hindsight/widgets/move_strips.dart';
import 'package:hindsight/widgets/review_recap.dart';
import 'package:hindsight/widgets/sfx.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  testWidgets('summary renders and Start Review opens the board', (tester) async {
    sfxEnabled = false;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));

    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Start Review'), findsOneWidget);
    expect(find.text('90.5'), findsOneWidget);

    await tester.tap(find.text('Start Review'));
    await tester.pumpAndSettle();
    expect(find.byType(ChessBoard), findsOneWidget);
  });

  for (final size in [const Size(2400, 1080), const Size(2560, 1600), const Size(1600, 2560)]) {
    testWidgets('review moves fits at $size', (tester) async {
      sfxEnabled = false;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));
      await tester.pumpWidget(MaterialApp(
        theme: appTheme(),
        home: ReviewMovesScreen(report: report, startFen: report.headers['FEN']!, initialPly: 3),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Next'), findsOneWidget);
      expect(tester.getRect(find.text('Next')).bottom, lessThanOrEqualTo(size.height / 2));
    });
  }

  testWidgets('recap Back to game button returns to last move', (tester) async {
    sfxEnabled = false;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));
    final lastPly = report.moves.length;

    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: ReviewMovesScreen(report: report, startFen: report.headers['FEN']!, initialPly: lastPly),
    ));
    await tester.pumpAndSettle();

    // Finish from the final ply to open the recap.
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewRecap), findsOneWidget);
    expect(find.text('Back to game'), findsOneWidget);

    // Back to game leaves the recap and returns to the final position.
    await tester.tap(find.text('Back to game'));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewRecap), findsNothing);
    expect(find.byType(ChessBoard), findsOneWidget);
    expect(tester.widget<GameMoveStrip>(find.byType(GameMoveStrip)).ply, lastPly);
  });

  testWidgets('GameMoveStrip shows icons and colors only for brilliant, great, and blunder', (tester) async {
    final json = jsonDecode(File('test/fixtures/report.json').readAsStringSync()) as Map<String, dynamic>;
    final raw = (json['moves'] as List).take(5).toList();
    final badges = ['brilliant', 'great', 'blunder', 'mistake', 'best'];
    final moves = [
      for (var i = 0; i < 5; i++)
        ReviewMove.fromJson({...(raw[i] as Map<String, dynamic>), 'badge': badges[i]}),
    ];

    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: GameMoveStrip(
          startFen: standardFen,
          moves: moves,
          ply: 4,
          currentKey: GlobalKey(),
          onSelect: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final icons = tester.widgetList<BadgeIcon>(find.byType(BadgeIcon)).toList();
    expect(icons.map((i) => i.badge).toList(), [Badge.brilliant, Badge.great, Badge.blunder]);
    for (final icon in icons) {
      expect(icon.size, 14);
    }
    for (final b in [Badge.brilliant, Badge.great, Badge.blunder]) {
      final idx = moves.indexWhere((m) => m.badge == b);
      final text = tester.widget<Text>(find.text(moves[idx].san));
      expect(text.style?.color, badgeMeta[b]!.color);
      expect(text.style?.fontSize, 16);
    }
    final mistakeText = tester.widget<Text>(find.text(moves[3].san));
    expect(mistakeText.style?.color, Colors.white);
    expect(mistakeText.style?.fontSize, 16);
    final bestText = tester.widget<Text>(find.text(moves[4].san));
    expect(bestText.style?.color, kMuted);
    expect(bestText.style?.fontSize, 16);
  });
}
