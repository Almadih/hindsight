import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/push.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSettings extends Fake implements NotificationSettings {
  _FakeSettings(this.authorizationStatus);
  @override
  final AuthorizationStatus authorizationStatus;
}

class _FakeMessaging extends Fake implements FirebaseMessaging {
  _FakeMessaging(this.status);
  AuthorizationStatus status;
  final calls = <String>[];
  int initialMessageCalls = 0;
  bool failInitialMessage = false;
  bool failSubscribe = false;
  RemoteMessage? initialMessage;

  @override
  Future<NotificationSettings> requestPermission({
    bool alert = true,
    bool announcement = false,
    bool badge = true,
    bool carPlay = false,
    bool criticalAlert = false,
    bool provisional = false,
    bool sound = true,
    bool providesAppNotificationSettings = false,
  }) async {
    calls.add('requestPermission');
    return _FakeSettings(status);
  }

  @override
  Future<NotificationSettings> getNotificationSettings() async {
    calls.add('getNotificationSettings');
    return _FakeSettings(status);
  }

  @override
  Future<RemoteMessage?> getInitialMessage() async {
    initialMessageCalls++;
    if (failInitialMessage) throw Exception('initial');
    return initialMessage;
  }

  @override
  Future<void> subscribeToTopic(String topic) async {
    if (failSubscribe) throw Exception('subscribe');
    calls.add('+$topic');
  }
  @override
  Future<void> unsubscribeFromTopic(String topic) async => calls.add('-$topic');
  @override
  Future<void> unregister() async => calls.add('unregister');
}

void main() {
  setUp(resetPushStateForTesting);

  group('syncPush', () {
    test('sideloaded installs join the APK topic', () async {
      final m = _FakeMessaging(AuthorizationStatus.authorized);
      expect(await syncPush(m, playInstall: false), isTrue);
      expect(m.calls, ['requestPermission', '+all']);
    });

    test('Play installs leave the APK topic for their own', () async {
      final m = _FakeMessaging(AuthorizationStatus.authorized);
      expect(await syncPush(m, playInstall: true), isTrue);
      expect(m.calls, ['requestPermission', '-all', '+play']);
    });

    test('without permission nothing is subscribed', () async {
      for (final s in [AuthorizationStatus.denied, AuthorizationStatus.deniedPermanently, AuthorizationStatus.notDetermined]) {
        resetPushStateForTesting();
        final m = _FakeMessaging(s);
        expect(await syncPush(m, playInstall: false), isFalse);
        expect(m.calls, ['requestPermission', 'unregister']);
      }
    });

    test('prompt: false checks settings without re-prompting', () async {
      final m = _FakeMessaging(AuthorizationStatus.authorized);
      expect(await syncPush(m, playInstall: false, prompt: false), isTrue);
      expect(m.calls, ['getNotificationSettings', '+all']);
    });
  });

  group('syncAndAttachPush', () {
    test('resume after late permission grant attaches listeners only once', () async {
      final m = _FakeMessaging(AuthorizationStatus.denied);
      final onMsg = StreamController<RemoteMessage>.broadcast();
      final onOpen = StreamController<RemoteMessage>.broadcast();
      final navKey = GlobalKey<NavigatorState>();
      final opened = <Uri>[];
      addTearDown(() async {
        await onMsg.close();
        await onOpen.close();
      });

      // Startup denied: no listeners attached yet.
      expect(
        await syncAndAttachPush(
          m,
          playInstall: false,
          prompt: true,
          onOpenUrl: opened.add,
          navKey: navKey,
          onMessage: onMsg.stream,
          onMessageOpenedApp: onOpen.stream,
        ),
        isFalse,
      );
      expect(m.initialMessageCalls, 0);

      // User enables notifications in Settings, then resumes app twice.
      m.status = AuthorizationStatus.authorized;
      m.calls.clear();
      expect(
        await syncAndAttachPush(
          m,
          playInstall: false,
          prompt: false,
          onOpenUrl: opened.add,
          navKey: navKey,
          onMessage: onMsg.stream,
          onMessageOpenedApp: onOpen.stream,
        ),
        isTrue,
      );
      expect(m.calls, ['getNotificationSettings', '+all']);
      expect(m.initialMessageCalls, 1);

      m.calls.clear();
      expect(
        await syncAndAttachPush(
          m,
          playInstall: false,
          prompt: false,
          onOpenUrl: opened.add,
          navKey: navKey,
          onMessage: onMsg.stream,
          onMessageOpenedApp: onOpen.stream,
        ),
        isTrue,
      );
      expect(m.calls, ['getNotificationSettings']);
      expect(m.initialMessageCalls, 1);

      onOpen.add(const RemoteMessage(data: {'url': 'https://hindsight.almadih.dev/review?g=abc'}));
      await pumpEventQueue();
      expect(opened, [Uri.parse('https://hindsight.almadih.dev/review?g=abc')]);
    });
  });

  group('push resilience', () {
    const link = 'https://hindsight.almadih.dev/review?g=abc';
    late _FakeMessaging m;
    late StreamController<RemoteMessage> onOpen;
    late List<Uri> opened;

    setUp(() {
      m = _FakeMessaging(AuthorizationStatus.authorized);
      onOpen = StreamController<RemoteMessage>.broadcast();
      opened = [];
    });
    tearDown(() => onOpen.close());

    Future<bool> sync() => syncAndAttachPush(
      m,
      playInstall: false,
      prompt: false,
      onOpenUrl: opened.add,
      navKey: GlobalKey<NavigatorState>(),
      onMessage: const Stream.empty(),
      onMessageOpenedApp: onOpen.stream,
    );

    test('a failing getInitialMessage keeps the opened-app listener', () async {
      m.failInitialMessage = true;
      expect(await sync(), isTrue);
      onOpen.add(const RemoteMessage(data: {'url': link}));
      await pumpEventQueue();
      expect(opened, [Uri.parse(link)]);
    });

    test('resume with unchanged permission makes no topic calls; a change re-syncs', () async {
      for (final (status, first) in [
        (AuthorizationStatus.authorized, '+all'),
        (AuthorizationStatus.denied, 'unregister'),
        (AuthorizationStatus.authorized, '+all'),
      ]) {
        m.status = status;
        m.calls.clear();
        await sync();
        await sync();
        expect(m.calls, ['getNotificationSettings', first, 'getNotificationSettings']);
      }
    });

    test('a failing subscribe still opens the launch link and is retried', () async {
      m.initialMessage = const RemoteMessage(data: {'url': link});
      m.failSubscribe = true;
      await expectLater(sync(), throwsException);
      expect(opened, [Uri.parse(link)]);

      m.failSubscribe = false;
      m.calls.clear();
      expect(await sync(), isTrue);
      expect(m.calls, ['getNotificationSettings', '+all']);
    });
  });

  group('parseNotificationUrl', () {
    test('accepts valid https URLs', () {
      final uri = parseNotificationUrl({'url': 'https://example.com/announcement'});
      expect(uri, isNotNull);
      expect(uri.toString(), 'https://example.com/announcement');
    });

    test('accepts Hindsight deep links', () {
      final uri = parseNotificationUrl({'url': 'https://hindsight.almadih.dev/review?g=abc123&ply=12'});
      expect(uri, isNotNull);
      expect(uri!.host, 'hindsight.almadih.dev');
      expect(uri.path, '/review');
      expect(uri.queryParameters['g'], 'abc123');
    });

    test('returns null for missing or empty url', () {
      expect(parseNotificationUrl({}), isNull);
      expect(parseNotificationUrl({'url': null}), isNull);
      expect(parseNotificationUrl({'url': ''}), isNull);
      expect(parseNotificationUrl({'url': '   '}), isNull);
    });

    test('rejects non-https and invalid schemes', () {
      expect(parseNotificationUrl({'url': 'http://hindsight.almadih.dev/review?g=abc'}), isNull);
      expect(parseNotificationUrl({'url': 'javascript:alert(1)'}), isNull);
      expect(parseNotificationUrl({'url': 'file:///etc/passwd'}), isNull);
      expect(parseNotificationUrl({'url': 'https://'}), isNull);
    });
  });
}
