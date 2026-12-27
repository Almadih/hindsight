import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/models.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/review_logic.dart';
import 'package:hindsight/screens/review_moves.dart';
import 'package:hindsight/screens/review_summary.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/widgets/accuracy_ring.dart';
import 'package:hindsight/widgets/board.dart';
import 'package:hindsight/widgets/sfx.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  testWidgets('landscape summary has two panes without overflow', (tester) async {
    tester.view.physicalSize = const Size(2400, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Start Review'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Evaluation graph')), findsOneWidget);
  });

  testWidgets('accuracy ring semantics', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: Row(children: [AccuracyRing(value: 68.4, light: true), AccuracyRing(value: null, light: false)])));
    expect(find.bySemanticsLabel(RegExp('Accuracy')), findsNWidgets(2));
    expect(tester.getSemantics(find.byType(AccuracyRing).first).value, '68.4 percent');
    expect(tester.getSemantics(find.byType(AccuracyRing).last).value, 'not available');
    h.dispose();
  });

  testWidgets('portrait summary tabs, breakdown labels, and key moments navigation', (tester) async {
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
    expect(tester.takeException(), isNull);

    final breakdownSelected = tester
        .widgetList<Semantics>(find.ancestor(of: find.text('Breakdown'), matching: find.byType(Semantics)))
        .any((s) => s.properties.selected == true);
    expect(breakdownSelected, isTrue);
    expect(find.text('Accuracy'), findsOneWidget);
    expect(find.text('Game Rating'), findsOneWidget);
    for (final b in badgeOrder) {
      expect(find.text(badgeMeta[b]!.label), findsOneWidget);
    }

    await tester.tap(find.text('Key moments'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('biggest swing'), findsOneWidget);
    expect(find.textContaining('Bxd5'), findsOneWidget);

    await tester.tap(find.textContaining('Bxd5'));
    await tester.pumpAndSettle();
    expect(find.byType(ChessBoard), findsOneWidget);
  });

  testWidgets('portrait 360x800 at 1.3x text scale renders tabs without overflow', (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(
          theme: appTheme(),
          home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Breakdown'), findsOneWidget);
    expect(find.text('Key moments'), findsOneWidget);

    await tester.tap(find.text('Key moments'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('zero key moments omits tab and renders breakdown and takeaway', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final json = jsonDecode(File('test/fixtures/report.json').readAsStringSync()) as Map<String, dynamic>;
    json['moves'] = (json['moves'] as List).take(2).toList();
    final report = Report.fromJson(json);

    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Key moments'), findsNothing);
    expect(find.text('Moves'), findsOneWidget);
    expect(find.textContaining('No single move decided it'), findsOneWidget);
  });

  testWidgets('winner accuracy ring renders and preserves semantics', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: AccuracyRing(value: 96.4, light: true, winner: true)),
    ));
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel(RegExp('Accuracy')), findsOneWidget);
    expect(tester.getSemantics(find.byType(AccuracyRing)).value, '96.4 percent');
    h.dispose();
  });

  testWidgets('tapping breakdown count opens first move for that side; zero does nothing', (tester) async {
    sfxEnabled = false;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final h = tester.ensureSemantics();
    try {
      final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));

      await tester.pumpWidget(MaterialApp(
        theme: appTheme(),
        home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!),
      ));
      await tester.pumpAndSettle();

      // White has 0 blunders: tapping the zero cell does nothing and has no button semantics.
      final blunderRow = find.ancestor(of: find.text('Blunder'), matching: find.byType(Row)).first;
      final zeroCell = find.descendant(of: blunderRow, matching: find.text('0'));
      expect(zeroCell, findsOneWidget);
      await tester.tap(zeroCell);
      await tester.pumpAndSettle();
      expect(find.byType(ReviewMovesScreen), findsNothing);
      expect(find.byType(ReviewSummaryScreen), findsOneWidget);

      // Black has 1 blunder at ply 46 (Re1+); button semantics must match.
      final blackBlunder = find.bySemanticsLabel('Black, 1 Blunder, open the first one');
      expect(blackBlunder, findsOneWidget);
      await tester.tap(blackBlunder);
      await tester.pumpAndSettle();
      final opened = tester.widget<ReviewMovesScreen>(find.byType(ReviewMovesScreen));
      expect(opened.initialPly, 46);
      expect(find.byType(ChessBoard), findsOneWidget);
    } finally {
      h.dispose();
    }
  });

  testWidgets('tapping White mistake count opens first White mistake', (tester) async {
    sfxEnabled = false;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final h = tester.ensureSemantics();
    try {
      final report = Report.fromJson(jsonDecode(File('test/fixtures/report.json').readAsStringSync()));

      await tester.pumpWidget(MaterialApp(
        theme: appTheme(),
        home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!),
      ));
      await tester.pumpAndSettle();

      final whiteMistake = find.bySemanticsLabel('White, 8 Mistake, open the first one');
      expect(whiteMistake, findsOneWidget);
      await tester.tap(whiteMistake);
      await tester.pumpAndSettle();
      expect(tester.widget<ReviewMovesScreen>(find.byType(ReviewMovesScreen)).initialPly, 5);
    } finally {
      h.dispose();
    }
  });

  testWidgets('phase icons show only the percentage on tap; null stages have no tooltip', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final json = jsonDecode(File('test/fixtures/report.json').readAsStringSync()) as Map<String, dynamic>;
    json['accuracy']['phases'] = {
      'white': {'opening': 86.6, 'middlegame': 71.2},
      'black': {'opening': 93.0},
    };
    final report = Report.fromJson(json);
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Endgame'));
    await tester.pumpAndSettle();

    expect(find.byType(Tooltip, skipOffstage: false).evaluate().where((e) => (e.widget as Tooltip).message!.endsWith('%')), hasLength(3));
    expect(find.text('–'), findsNWidgets(3));
    expect(find.ancestor(of: find.text('–'), matching: find.byType(Tooltip)), findsNothing);

    expect(find.text('87%'), findsNothing);
    // Tap the padding beside the 20px icon, not the icon itself.
    await tester.tapAt(tester.getCenter(find.byTooltip('87%')) + const Offset(20, 0));
    await tester.pumpAndSettle();
    expect(find.text('87%'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('87%'), findsNothing);
  });
}
