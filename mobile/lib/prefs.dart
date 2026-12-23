import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted settings; mirrors the web's localStorage keys (lib/me.ts, Review.tsx).
late final SharedPreferences prefs;

Future<void> initPrefs() async => prefs = await SharedPreferences.getInstance();

/// Analysis depth by quality, same as web/lib/engine/pool.ts QUALITY_DEPTH.
const qualityDepth = {'quick': 14, 'standard': 16, 'deep': 18};

String get quality => prefs.getString('hindsight_quality') ?? 'quick'; // phones: depth 14 is ~2.6x faster than 16 (measured)
set quality(String v) => prefs.setString('hindsight_quality', v);

bool get soundOn => prefs.getBool('sound') ?? true;
set soundOn(bool v) => prefs.setBool('sound', v);

/// Usernames the user has looked up, most recent first, max 5 (web/lib/me.ts).
List<String> get myUsernames => prefs.getStringList('hindsight:me') ?? const [];
void rememberMe(String username) {
  final u = username.trim();
  if (u.isEmpty) return;
  prefs.setStringList('hindsight:me', [u, ...myUsernames.where((x) => x.toLowerCase() != u.toLowerCase())].take(5).toList());
}

/// Whether the user agreed to the terms, which Google Play requires before they can add games others can see.
bool get termsAccepted => prefs.getBool('hindsight_terms_accepted') ?? false;
set termsAccepted(bool v) => prefs.setBool('hindsight_terms_accepted', v);

/// Players whose games are hidden on this device. Names are compared without case.
final blockedChanged = ValueNotifier(0);
List<String> get blockedPlayers => prefs.getStringList('hindsight:blocked') ?? const [];
bool isBlocked(String? name) => name != null && blockedPlayers.any((b) => b.toLowerCase() == name.trim().toLowerCase());
void blockPlayer(String name) {
  if (isBlocked(name)) return;
  prefs.setStringList('hindsight:blocked', [...blockedPlayers, name.trim()]);
  blockedChanged.value++;
}

void unblockPlayer(String name) {
  prefs.setStringList('hindsight:blocked', [for (final b in blockedPlayers) if (b.toLowerCase() != name.trim().toLowerCase()) b]);
  blockedChanged.value++;
}

String get lastPlatform => prefs.getString('platform') ?? 'chesscom';
set lastPlatform(String v) => prefs.setString('platform', v);

String? get dismissedUpdateVersion => prefs.getString('hindsight_dismissed_update');
set dismissedUpdateVersion(String? v) =>
    v == null ? prefs.remove('hindsight_dismissed_update') : prefs.setString('hindsight_dismissed_update', v);
