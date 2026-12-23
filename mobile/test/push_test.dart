import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/push.dart';

class _FakeSettings extends Fake implements NotificationSettings {
  _FakeSettings(this.authorizationStatus);
  @override
  final AuthorizationStatus authorizationStatus;
}

class _FakeMessaging extends Fake implements FirebaseMessaging {
  _FakeMessaging(this.status);
  final AuthorizationStatus status;
  final calls = <String>[];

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
  }) async => _FakeSettings(status);
  @override
  Future<void> subscribeToTopic(String topic) async => calls.add('+$topic');
  @override
  Future<void> unsubscribeFromTopic(String topic) async => calls.add('-$topic');
  @override
  Future<void> unregister() async => calls.add('unregister');
}

void main() {
  group('syncPush', () {
    test('sideloaded installs join the APK topic', () async {
      final m = _FakeMessaging(AuthorizationStatus.authorized);
      expect(await syncPush(m, playInstall: false), isTrue);
      expect(m.calls, ['+all']);
    });

    test('Play installs leave the APK topic for their own', () async {
      final m = _FakeMessaging(AuthorizationStatus.authorized);
      expect(await syncPush(m, playInstall: true), isTrue);
      expect(m.calls, ['-all', '+play']);
    });

    test('without permission nothing is subscribed', () async {
      for (final s in [AuthorizationStatus.denied, AuthorizationStatus.deniedPermanently, AuthorizationStatus.notDetermined]) {
        final m = _FakeMessaging(s);
        expect(await syncPush(m, playInstall: false), isFalse);
        expect(m.calls, ['unregister']);
      }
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
