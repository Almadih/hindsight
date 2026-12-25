import 'dart:convert';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/foundation.dart' show listEquals;

import 'position_setup.dart';
import 'prefs.dart';
import 'review_logic.dart';

const positionsKey = 'hindsight:positions';
const maxPositionHistory = 100;

/// One analyzed position saved on the device.
class SavedPosition {
  const SavedPosition({
    required this.fen,
    required this.moves,
    required this.time,
    required this.finalFen,
    required this.sans,
  });

  /// Normalised six-field starting FEN.
  final String fen;

  /// Valid UCI moves played from [fen], in standard castling notation.
  final List<String> moves;

  /// Last time this entry was opened or updated (epoch ms).
  final int time;

  /// Position after replaying [moves] from [fen].
  final String finalFen;

  /// SAN notation of [moves] from [fen], for display without replaying on scroll.
  final List<String> sans;

  bool get blackToMove => fen.split(' ')[1] == 'b';

  String toJson() => jsonEncode({'fen': fen, 'moves': moves, 'time': time});
}

/// Validates and replays a stored JSON entry; returns null for corrupt or illegal data.
/// Illegal moves truncate the line at the first invalid move.
SavedPosition? parseSavedPosition(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return null;
  }
  if (decoded is! Map) return null;
  final rawFen = decoded['fen'];
  final rawTime = decoded['time'];
  final rawMoves = decoded['moves'];
  if (rawFen is! String || rawTime is! int || rawMoves is! List) return null;

  final validated = positionFen(rawFen);
  final startFen = validated.fen;
  if (startFen == null) return null;

  var pos = positionOf(startFen);
  if (pos == null) return null;

  final moves = <String>[];
  final sans = <String>[];
  for (final item in rawMoves) {
    if (item is! String) break;
    final dc.Move? parsed;
    try {
      parsed = dc.Move.parse(item);
    } catch (_) {
      break;
    }
    if (parsed is! dc.NormalMove) break;
    final norm = pos!.normalizeMove(parsed);
    final res = playUci(pos, norm.uci);
    if (res == null) break;
    moves.add(standardUci(pos, norm));
    sans.add(res.$2);
    pos = res.$1;
  }

  return SavedPosition(
    fen: startFen,
    moves: List.unmodifiable(moves),
    time: rawTime,
    finalFen: pos!.fen,
    sans: List.unmodifiable(sans),
  );
}

SavedPosition? _buildEntry(String fen, List<String> ucis, int time) {
  final validated = positionFen(fen);
  final startFen = validated.fen;
  if (startFen == null) return null;
  var pos = positionOf(startFen);
  if (pos == null) return null;
  final moves = <String>[];
  final sans = <String>[];
  for (final uci in ucis) {
    final dc.Move? parsed;
    try {
      parsed = dc.Move.parse(uci);
    } catch (_) {
      break;
    }
    if (parsed is! dc.NormalMove) break;
    final norm = pos!.normalizeMove(parsed);
    final res = playUci(pos, norm.uci);
    if (res == null) break;
    moves.add(standardUci(pos, norm));
    sans.add(res.$2);
    pos = res.$1;
  }
  return SavedPosition(
    fen: startFen,
    moves: List.unmodifiable(moves),
    time: time,
    finalFen: pos!.fen,
    sans: List.unmodifiable(sans),
  );
}

/// Valid saved positions, newest first. Corrupt or illegal entries are skipped.
List<SavedPosition> loadPositions() {
  final raw = prefs.getStringList(positionsKey) ?? const [];
  final out = <SavedPosition>[];
  for (final s in raw) {
    final entry = parseSavedPosition(s);
    if (entry != null) out.add(entry);
    if (out.length >= maxPositionHistory) break;
  }
  return out;
}

bool _isPrefix(List<String> prefix, List<String> full) {
  if (prefix.length > full.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (prefix[i] != full[i]) return false;
  }
  return true;
}

// Writes are chained so rapid moves always finish in order with the latest state stored.
Future<void> _writeQueue = Future.value();

Future<void> _writeEntries(List<SavedPosition> entries) {
  final encoded = [for (final e in entries.take(maxPositionHistory)) e.toJson()];
  // Calling setStringList directly updates SharedPreferences' in-memory cache immediately
  // while the chained future keeps disk writes strictly ordered.
  final write = prefs.setStringList(positionsKey, encoded);
  _writeQueue = _writeQueue.then((_) => write.then((_) {}, onError: (_) {}));
  return _writeQueue;
}

/// Saves [fen] + [moves] at the top of the history.
///
/// - When [replaces] is non-null, the previous entry with the same [fen] and [replaces]
///   moves is updated in place (even if a branch changed the line).
/// - When [moves] is empty and [replaces] is null, an existing entry with the same [fen]
///   is moved to the top without wiping its moves or adding an empty duplicate.
/// - Other entries with the same [fen] whose moves are equal to or a prefix of [moves]
///   are dropped.
///
/// Returns the saved entry's moves (null if opening an empty start bumped an existing entry).
List<String>? savePosition(
  String fen,
  List<String> moves, {
  List<String>? replaces,
  int? time,
}) {
  final now = time ?? DateTime.now().millisecondsSinceEpoch;
  final entry = _buildEntry(fen, moves, now);
  if (entry == null) return null;

  final list = loadPositions();

  // Opening a start position with no moves yet must not wipe or duplicate an existing entry.
  if (entry.moves.isEmpty && replaces == null) {
    final existingIdx = list.indexWhere((e) => e.fen == entry.fen);
    if (existingIdx != -1) {
      final existing = list.removeAt(existingIdx);
      final bumped = SavedPosition(
        fen: existing.fen,
        moves: existing.moves,
        time: now,
        finalFen: existing.finalFen,
        sans: existing.sans,
      );
      list.insert(0, bumped);
      _writeEntries(list);
      return null;
    }
  }

  list.removeWhere((e) {
    if (e.fen != entry.fen) return false;
    if (replaces != null && listEquals(e.moves, replaces)) return true;
    return _isPrefix(e.moves, entry.moves);
  });

  list.insert(0, entry);
  _writeEntries(list);
  return entry.moves;
}

/// Deletes the entry at [index] and returns it (or null if out of range).
SavedPosition? deletePositionAt(int index) {
  final list = loadPositions();
  if (index < 0 || index >= list.length) return null;
  final removed = list.removeAt(index);
  _writeEntries(list);
  return removed;
}

/// Restores [entry] at [index] (clamped to valid range).
void restorePosition(int index, SavedPosition entry) {
  final list = loadPositions();
  list.removeWhere((e) => e.fen == entry.fen && listEquals(e.moves, entry.moves));
  final at = index.clamp(0, list.length);
  list.insert(at, entry);
  _writeEntries(list);
}

/// Clears all saved positions.
Future<void> clearPositions() => prefs.remove(positionsKey);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Friendly relative date: "Today 14:05", "Yesterday", "25 Dec", or "25 Dec 2025".
String formatPositionDate(int millis, {DateTime? now}) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) {
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return 'Today $h:$m';
  }
  if (diff == 1) return 'Yesterday';
  final month = _months[d.month - 1];
  return d.year == ref.year ? '${d.day} $month' : '${d.day} $month ${d.year}';
}
