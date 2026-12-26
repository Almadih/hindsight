import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'update_check.dart';

/// Sideloaded installs. Its messages may link to the APK download.
const broadcastTopic = 'all';

/// Google Play installs. Never send this topic a link to the APK download (Play forbids updates from outside Play).
const playTopic = 'play';

bool _listenersAttached = false;
void Function(Uri)? _onOpenUrl;
GlobalKey<NavigatorState>? _navKey;

/// Last topic state sent to Firebase, so a resume with nothing new makes no network calls. Null after a failure.
(bool playInstall, bool allowed)? _synced;

@visibleForTesting
void resetPushStateForTesting() {
  _listenersAttached = false;
  _onOpenUrl = null;
  _navKey = null;
  _synced = null;
}

/// Joins the topic for this install, or drops the Firebase registration when notifications aren't allowed.
/// When [prompt] is false (e.g. on app resume), checks current settings without re-prompting the OS dialog.
/// [onAuthorized] runs before the topic calls, so a failing topic call can't block it.
/// Returns whether push is on.
Future<bool> syncPush(
  FirebaseMessaging messaging, {
  required bool playInstall,
  bool prompt = true,
  Future<void> Function()? onAuthorized,
}) async {
  final settings = prompt ? await messaging.requestPermission() : await messaging.getNotificationSettings();
  final status = settings.authorizationStatus;
  final allowed = status == AuthorizationStatus.authorized || status == AuthorizationStatus.provisional;
  if (allowed) await onAuthorized?.call();

  final state = (playInstall, allowed);
  if (_synced == state) return allowed;
  _synced = state; // before the calls: the permission dialog can trigger a resume while launch is still syncing
  try {
    if (!allowed) {
      await messaging.unregister(); // versions up to 1.1.1 subscribed without permission
    } else {
      // A sideloaded install that later updates through Play is still on the APK topic.
      if (playInstall) await messaging.unsubscribeFromTopic(broadcastTopic);
      await messaging.subscribeToTopic(playInstall ? playTopic : broadcastTopic);
    }
  } catch (_) {
    _synced = null;
    rethrow;
  }
  return allowed;
}

Uri? parseNotificationUrl(Map<String, dynamic> data) {
  final raw = data['url'];
  if (raw is! String || raw.trim().isEmpty) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}

/// Attaches FCM foreground/opened-app/initial-message listeners at most once.
@visibleForTesting
Future<bool> attachPushListenersOnce(
  FirebaseMessaging messaging, {
  required void Function(Uri) onOpenUrl,
  required GlobalKey<NavigatorState> navKey,
  Stream<RemoteMessage>? onMessage,
  Stream<RemoteMessage>? onMessageOpenedApp,
}) async {
  if (_listenersAttached) return false;
  (onMessage ?? FirebaseMessaging.onMessage).listen((msg) {
    final ctx = navKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    final title = msg.notification?.title ?? '';
    final body = msg.notification?.body ?? '';
    final text = [title, body].where((s) => s.isNotEmpty).join(' — ');
    if (text.isEmpty) return;

    final url = parseNotificationUrl(msg.data);
    ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        action: url == null ? null : SnackBarAction(label: 'Open', onPressed: () => onOpenUrl(url)),
      ),
    );
  });

  (onMessageOpenedApp ?? FirebaseMessaging.onMessageOpenedApp).listen((msg) {
    final url = parseNotificationUrl(msg.data);
    if (url != null) onOpenUrl(url);
  });

  _listenersAttached = true;

  // Not retried: a launch link opened on some later resume would be a surprise.
  try {
    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      final url = parseNotificationUrl(initial.data);
      if (url != null) onOpenUrl(url);
    }
  } catch (_) {}
  return true;
}

/// Syncs push topic/permission and attaches listeners once when allowed.
@visibleForTesting
Future<bool> syncAndAttachPush(
  FirebaseMessaging messaging, {
  required bool playInstall,
  required bool prompt,
  required void Function(Uri) onOpenUrl,
  required GlobalKey<NavigatorState> navKey,
  Stream<RemoteMessage>? onMessage,
  Stream<RemoteMessage>? onMessageOpenedApp,
}) async {
  return syncPush(
    messaging,
    playInstall: playInstall,
    prompt: prompt,
    onAuthorized: () => attachPushListenersOnce(
      messaging,
      onOpenUrl: onOpenUrl,
      navKey: navKey,
      onMessage: onMessage,
      onMessageOpenedApp: onMessageOpenedApp,
    ),
  );
}

Future<void> initPush({
  required void Function(Uri) onOpenUrl,
  required GlobalKey<NavigatorState> navKey,
}) async {
  _onOpenUrl = onOpenUrl;
  _navKey = navKey;
  try {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    await syncAndAttachPush(
      messaging,
      playInstall: isPlayInstall(await PackageInfo.fromPlatform()),
      prompt: true,
      onOpenUrl: onOpenUrl,
      navKey: navKey,
    );
  } catch (_) {}
}

/// Resume-safe push sync: checks permission without re-prompting and attaches listeners at most once.
Future<void> refreshPushOnResume() async {
  final onOpenUrl = _onOpenUrl;
  final navKey = _navKey;
  if (onOpenUrl == null || navKey == null) return;
  try {
    final messaging = FirebaseMessaging.instance;
    await syncAndAttachPush(
      messaging,
      playInstall: isPlayInstall(await PackageInfo.fromPlatform()),
      prompt: false,
      onOpenUrl: onOpenUrl,
      navKey: navKey,
    );
  } catch (_) {}
}
