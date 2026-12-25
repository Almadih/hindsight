import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'update_check.dart';

/// Sideloaded installs. Its messages may link to the APK download.
const broadcastTopic = 'all';

/// Google Play installs. Never send this topic a link to the APK download (Play forbids updates from outside Play).
const playTopic = 'play';

/// Joins the topic for this install, or drops the Firebase registration when notifications aren't allowed.
/// Returns whether push is on.
Future<bool> syncPush(FirebaseMessaging messaging, {required bool playInstall}) async {
  final status = (await messaging.requestPermission()).authorizationStatus;
  if (status != AuthorizationStatus.authorized && status != AuthorizationStatus.provisional) {
    await messaging.unregister(); // versions up to 1.1.1 subscribed without permission
    return false;
  }
  // A sideloaded install that later updates through Play is still on the APK topic.
  if (playInstall) await messaging.unsubscribeFromTopic(broadcastTopic);
  await messaging.subscribeToTopic(playInstall ? playTopic : broadcastTopic);
  return true;
}

Uri? parseNotificationUrl(Map<String, dynamic> data) {
  final raw = data['url'];
  if (raw is! String || raw.trim().isEmpty) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}

Future<void> initPush({
  required void Function(Uri) onOpenUrl,
  required GlobalKey<NavigatorState> navKey,
}) async {
  try {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    if (!await syncPush(messaging, playInstall: isPlayInstall(await PackageInfo.fromPlatform()))) return;

    FirebaseMessaging.onMessage.listen((msg) {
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

    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      final url = parseNotificationUrl(initial.data);
      if (url != null) onOpenUrl(url);
    }

    FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      final url = parseNotificationUrl(msg.data);
      if (url != null) onOpenUrl(url);
    });
  } catch (_) {}
}
