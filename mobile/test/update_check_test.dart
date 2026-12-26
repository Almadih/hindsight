import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/api.dart' as api;
import 'package:hindsight/models.dart';
import 'package:hindsight/prefs.dart';
import 'package:hindsight/theme.dart';
import 'package:hindsight/update_check.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
  });

  setUp(() async {
    await prefs.clear();
  });

  group('compareVersions', () {
    test('compares numeric segments properly', () {
      expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
      expect(compareVersions('1.0.9', '1.0.10'), lessThan(0));
      expect(compareVersions('1.2.0', '1.1.99'), greaterThan(0));
      expect(compareVersions('2.0', '1.9.9'), greaterThan(0));
    });

    test('strips +build and -pre suffixes', () {
      expect(compareVersions('1.0.9+10', '1.0.9+99'), 0);
      expect(compareVersions('1.1.0-beta.1', '1.0.9'), greaterThan(0));
      expect(compareVersions('1.0.10-rc1+42', '1.0.9+10'), greaterThan(0));
    });

    test('handles malformed input gracefully', () {
      expect(compareVersions('', '0.0.0'), 0);
      expect(compareVersions('abc', '0.0.1'), lessThan(0));
      expect(compareVersions('1.2.x', '1.2.0'), 0);
    });
  });

  group('evaluateUpdate', () {
    const config = AppConfig(
      latestVersion: '1.0.10',
      minVersion: '1.0.5',
      title: 'Update available',
      message: 'New features!',
      storeUrl: 'https://github.com/Almadih/hindsight/releases/latest/download/hindsight.apk',
    );

    test('returns null when up-to-date', () {
      expect(evaluateUpdate('1.0.10', config), isNull);
      expect(evaluateUpdate('1.0.11', config), isNull);
    });

    test('returns casual prompt when behind latestVersion', () {
      final prompt = evaluateUpdate('1.0.9', config);
      expect(prompt, isNotNull);
      expect(prompt!.required, isFalse);
      expect(prompt.version, '1.0.10');
    });

    test('returns null when casual update was dismissed', () {
      expect(evaluateUpdate('1.0.9', config, dismissedVersion: '1.0.10'), isNull);
    });

    test('re-prompts when a newer version is released after dismissal', () {
      const newer = AppConfig(
        latestVersion: '1.0.11',
        minVersion: '1.0.5',
        title: 'Update available',
        message: 'Even newer!',
        storeUrl: 'https://github.com/Almadih/hindsight/releases/latest/download/hindsight.apk',
      );
      final prompt = evaluateUpdate('1.0.9', newer, dismissedVersion: '1.0.10');
      expect(prompt, isNotNull);
      expect(prompt!.required, isFalse);
      expect(prompt.version, '1.0.11');
    });

    test('required update overrides dismissed version', () {
      final prompt = evaluateUpdate('1.0.4', config, dismissedVersion: '1.0.10');
      expect(prompt, isNotNull);
      expect(prompt!.required, isTrue);
    });
  });

  group('isAllowedStoreUri', () {
    test('allows https and market schemes', () {
      expect(isAllowedStoreUri(Uri.parse('https://github.com/Almadih/hindsight/releases/latest/download/hindsight.apk')), isTrue);
      expect(isAllowedStoreUri(Uri.parse('market://details?id=dev.almadih.hindsight')), isTrue);
    });

    test('rejects insecure or non-store schemes', () {
      expect(isAllowedStoreUri(Uri.parse('http://example.com')), isFalse);
      expect(isAllowedStoreUri(Uri.parse('javascript:alert(1)')), isFalse);
      expect(isAllowedStoreUri(Uri.parse('https://')), isFalse);
    });
  });

  testWidgets('casual update dialog persists dismissal on Later', (tester) async {
    const prompt = UpdatePrompt(
      required: false,
      version: '1.0.10',
      title: 'Update available',
      message: 'Please update.',
      storeUrl: 'https://github.com/Almadih/hindsight/releases/latest/download/hindsight.apk',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showUpdateDialog(ctx, prompt),
              child: const Text('Trigger'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsNothing);
    expect(dismissedUpdateVersion, '1.0.10');
  });

  testWidgets('required update dialog is non-dismissible and blocks back pop', (tester) async {
    const prompt = UpdatePrompt(
      required: true,
      version: '2.0.0',
      title: 'Update required',
      message: 'Critical update.',
      storeUrl: 'https://github.com/Almadih/hindsight/releases/latest/download/hindsight.apk',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showUpdateDialog(ctx, prompt),
              child: const Text('Trigger'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pumpAndSettle();

    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
    expect(find.text('Later'), findsNothing);

    final popScope = tester.widget<PopScope>(find.byType(PopScope));
    expect(popScope.canPop, isFalse);

    // Tapping outside barrier must not dismiss the required dialog.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Update required'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop(); // reset the open-dialog guard for later tests
    await tester.pumpAndSettle();
  });

  for (final (installer, prompts) in [('com.android.vending', false), ('com.android.chrome', true), (null, true)]) {
    testWidgets('checkForUpdate prompts=$prompts when installed by $installer', (tester) async {
      PackageInfo.setMockInitialValues(
        appName: 'Hindsight', packageName: 'dev.almadih.hindsight', version: '1.0.0', buildNumber: '1',
        buildSignature: '', installerStore: installer,
      );
      final old = api.client;
      addTearDown(() => api.client = old);
      var fetched = false;
      api.client = MockClient((_) async {
        fetched = true;
        return http.Response(
          jsonEncode({'latest_version': '2.0.0', 'min_version': '1.5.0', 'title': null, 'message': null, 'store_url': 'https://example.com/a.apk'}),
          200,
        );
      });
      await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold()));
      checkForUpdate(tester.element(find.byType(Scaffold)), force: true);
      await tester.pumpAndSettle();
      expect(fetched, isTrue); // Play installs still count as active users
      expect(find.text('Update now'), prompts ? findsOneWidget : findsNothing);
      if (prompts) {
        tester.state<NavigatorState>(find.byType(Navigator)).pop(); // reset the open-dialog guard for the next case
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('checkForUpdate retries after a failed fetch without locking cooldown', (tester) async {
    resetUpdateCheckForTesting();
    PackageInfo.setMockInitialValues(
      appName: 'Hindsight', packageName: 'dev.almadih.hindsight', version: '1.0.0', buildNumber: '1',
      buildSignature: '', installerStore: 'com.android.vending',
    );
    final old = api.client;
    addTearDown(() {
      api.client = old;
      resetUpdateCheckForTesting();
    });
    var calls = 0;
    api.client = MockClient((_) async {
      calls++;
      if (calls == 1) return http.Response('err', 500);
      return http.Response(
        jsonEncode({'latest_version': '1.0.0', 'min_version': '1.0.0', 'title': '', 'message': '', 'store_url': ''}),
        200,
      );
    });
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold()));
    final ctx = tester.element(find.byType(Scaffold));
    await checkForUpdate(ctx);
    expect(calls, 1);

    // Failed fetch must not start the 15-minute cooldown.
    await checkForUpdate(ctx);
    expect(calls, 2);

    // Successful fetch starts the cooldown.
    await checkForUpdate(ctx);
    expect(calls, 2);
  });

  testWidgets('overlapping checkForUpdate calls issue one fetch', (tester) async {
    resetUpdateCheckForTesting();
    PackageInfo.setMockInitialValues(
      appName: 'Hindsight', packageName: 'dev.almadih.hindsight', version: '1.0.0', buildNumber: '1',
      buildSignature: '', installerStore: 'com.android.vending',
    );
    final old = api.client;
    addTearDown(() {
      api.client = old;
      resetUpdateCheckForTesting();
    });
    var calls = 0;
    api.client = MockClient((_) async {
      calls++;
      return http.Response(
        jsonEncode({'latest_version': '1.0.0', 'min_version': '1.0.0', 'title': '', 'message': '', 'store_url': ''}),
        200,
      );
    });
    await tester.pumpWidget(MaterialApp(theme: appTheme(), home: const Scaffold()));
    final ctx = tester.element(find.byType(Scaffold));
    await Future.wait([checkForUpdate(ctx), checkForUpdate(ctx)]);
    expect(calls, 1);

    // The guard is released afterwards.
    await checkForUpdate(ctx, force: true);
    expect(calls, 2);
  });
}
