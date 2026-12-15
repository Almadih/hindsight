import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/models.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/review_logic.dart';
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
}
