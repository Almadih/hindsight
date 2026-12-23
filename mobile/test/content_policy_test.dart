import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/api.dart' as api;
import 'package:hindsight/models.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/screens/analyzing.dart';
import 'package:hindsight/screens/home.dart';
import 'package:hindsight/screens/review_summary.dart';
import 'package:hindsight/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Google Play's user content rules: accept terms first, report games and players, block players.
void main() {
  late List<http.Request> sent;
  final json = jsonDecode(File('test/fixtures/report.json').readAsStringSync()) as Map<String, dynamic>;
  json['headers'] = {...json['headers'] as Map, 'White': 'RudeName', 'Black': 'Me'};
  final report = Report.fromJson(json);

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  setUp(() async {
    await prefs.clear();
    rememberMe('me');
    sent = [];
    final prev = api.client;
    api.client = MockClient((req) async {
      sent.add(req);
      return http.Response('{"detail":"stopped by test"}', 500);
    });
    addTearDown(() => api.client = prev);
  });

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  testWidgets('nothing is sent until the terms are accepted, and they are asked once', (tester) async {
    tall(tester);
    const screen = AnalyzingScreen(pgn: '1. e4 e5 *');
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: screen));
    await tester.pumpAndSettle();
    expect(find.text('I agree'), findsOneWidget);
    expect(sent, isEmpty);

    await tester.tap(find.text('I agree'));
    await tester.pumpAndSettle();
    expect(sent.single.url.path, '/api/analyze');
    expect(find.text('I agree'), findsNothing);

    await tester.pumpWidget(MaterialApp(key: UniqueKey(), theme: appTheme(), home: screen));
    await tester.pumpAndSettle();
    expect(find.text('I agree'), findsNothing);
    expect(sent, hasLength(2));
  });

  Future<void> openMenu(WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const HomeScreen()));
    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(builder: (_) => ReviewSummaryScreen(report: report, startFen: report.headers['FEN']!)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
  }

  testWidgets('a player can be reported from the review menu', (tester) async {
    await openMenu(tester);
    await tester.tap(find.text('Report game or player'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('White: RudeName'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Offensive or inappropriate'));
    await tester.pumpAndSettle();
    expect(jsonDecode(sent.single.body), {'game_hash': report.hash, 'ply': 0, 'reason': 'White player: Offensive or inappropriate'});
  });

  testWidgets('blocking hides the player, and they can be unblocked from home', (tester) async {
    await openMenu(tester);
    await tester.tap(find.text('Block player'));
    await tester.pumpAndSettle();
    expect(find.text('Block Me'), findsNothing); // your own name is not offered
    await tester.tap(find.text('Block RudeName'));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewSummaryScreen), findsNothing);
    expect(() => api.checkBlocked(['Me', 'rudename']), throwsA(isA<api.ApiError>()));

    await tester.tap(find.text('Blocked players'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unblock RudeName'));
    await tester.pumpAndSettle();
    expect(find.text('Blocked players'), findsNothing);
    api.checkBlocked(['Me', 'RudeName']);
  });

  testWidgets('a game with a blocked player is not sent or shown', (tester) async {
    tall(tester);
    termsAccepted = true;
    blockPlayer('RudeName');
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const AnalyzingScreen(pgn: '[White "rudename"]\n\n1. e4 e5 *')));
    await tester.pumpAndSettle();
    expect(find.textContaining('You blocked rudename'), findsOneWidget);
    expect(sent, isEmpty);
  });
}
