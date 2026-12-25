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
    required this.raw,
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

  /// The stored string, which identifies this entry for delete and Undo.
  final String raw;

  bool get blackToMove => fen.split(' ')[1] == 'b';
}

/// Replays [ucis] (strings) from [start], stopping at the first bad or illegal one.
/// `fens` starts with [start]; `ucis` are in standard castling notation.
({List<String> fens, List<String> sans, List<String> ucis}) replayLine(String start, List<Object?> ucis) {
  final line = (fens: [start], sans: <String>[], ucis: <String>[]);
  var pos = positionOf(start);
  for (final item in ucis) {
    if (pos == null || item is! String) break;
    final dc.Move? parsed;
    try {
      parsed = dc.Move.parse(item);
    } catch (_) {
      break;
    }
    if (parsed is! dc.NormalMove) break;
    final norm = pos.normalizeMove(parsed);
    final res = playUci(pos, norm.uci);
    if (res == null) break;
    line.fens.add(res.$1.fen);
    line.sans.add(res.$2);
    line.ucis.add(standardUci(pos, norm));
    pos = res.$1;
  }
  return line;
}

/// Decodes a stored entry without replaying it; null when it isn't one.
({String fen, List<Object?> moves, int time})? _decode(String raw) {
  try {
    if (jsonDecode(raw) case {'fen': final String fen, 'moves': final List<Object?> moves, 'time': final int time}
        when time.abs() <= 8640000000000000) { // DateTime throws beyond this
      return (fen: fen, moves: moves, time: time);
    }
  } catch (_) {}
  return null;
}

/// Validates and replays a stored JSON entry; returns null for corrupt or illegal data.
/// Illegal moves truncate the line at the first invalid move.
SavedPosition? parseSavedPosition(String raw) {
  final entry = _decode(raw);
  if (entry == null) return null;
  final fen = positionFen(entry.fen).fen;
  if (fen == null || positionOf(fen) == null) return null;
  final line = replayLine(fen, entry.moves);
  return SavedPosition(
    fen: fen,
    moves: List.unmodifiable(line.ucis),
    time: entry.time,
    finalFen: line.fens.last,
    sans: List.unmodifiable(line.sans),
    raw: raw,
  );
}

/// The stored strings as a growable list; empty when the value isn't a string list.
List<String> _read() {
  try {
    return [...?prefs.getStringList(positionsKey)];
  } catch (_) {
    return [];
  }
}

// SharedPreferences updates its in-memory cache at once, so no write needs awaiting.
void _write(List<String> raw) => prefs.setStringList(positionsKey, raw.take(maxPositionHistory).toList()).ignore();

/// Valid saved positions, newest first. Corrupt or illegal entries are skipped.
List<SavedPosition> loadPositions() => _read().map(parseSavedPosition).nonNulls.take(maxPositionHistory).toList();

bool _startsWith(List<Object?> line, List<Object?> prefix) =>
    prefix.length <= line.length && listEquals(line.sublist(0, prefix.length), prefix);

/// Saves [fen] + [moves] (legal standard UCI) at the top of the history.
///
/// [replaces] is what this screen saved last: that entry is updated, even if a branch changed the line.
/// If another entry with the same start equals or extends [moves], it moves to the top instead, this
/// screen's entry is dropped and null is returned, so a later move never overwrites the stored line.
/// Otherwise shorter lines that [moves] extends are dropped and [moves] is returned.
List<String>? savePosition(String fen, List<String> moves, {List<String>? replaces, int? time}) {
  final start = positionFen(fen).fen;
  if (start == null || positionOf(start) == null) return null;
  final now = time ?? DateTime.now().millisecondsSinceEpoch;
  final list = _read();
  // Compares decoded JSON only: replaying every entry on each move is too slow.
  List<Object?>? movesOf(String raw) {
    final e = _decode(raw);
    return e != null && e.fen == start ? e.moves : null;
  }

  final own = replaces == null ? -1 : list.indexWhere((s) => listEquals(movesOf(s), replaces));
  if (own != -1) list.removeAt(own);
  final other = list.indexWhere((s) {
    final m = movesOf(s);
    return m != null && _startsWith(m, moves);
  });
  if (other != -1) {
    final kept = movesOf(list[other])!;
    list.removeAt(other);
    list.insert(0, jsonEncode({'fen': start, 'moves': kept, 'time': now}));
  } else {
    list.removeWhere((s) {
      final m = movesOf(s);
      return m != null && _startsWith(moves, m);
    });
    list.insert(0, jsonEncode({'fen': start, 'moves': moves, 'time': now}));
  }
  _write(list);
  return other != -1 ? null : moves;
}

/// Deletes [entry].
void deletePosition(SavedPosition entry) => _write(_read()..remove(entry.raw));

/// Puts a deleted [entry] back where its time belongs (newest first).
void restorePosition(SavedPosition entry) {
  final list = _read()
    ..removeWhere((s) {
      final e = _decode(s);
      return e != null && e.fen == entry.fen && listEquals(e.moves, entry.moves);
    });
  final at = list.indexWhere((s) => (_decode(s)?.time ?? entry.time) < entry.time);
  list.insert(at == -1 ? list.length : at, entry.raw);
  _write(list);
}

/// Clears all saved positions.
Future<void> clearPositions() => prefs.remove(positionsKey);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Friendly relative date: "Today 14:05", "Yesterday", "25 Dec", or "25 Dec 2025".
String formatPositionDate(int millis, {DateTime? now}) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final ref = now ?? DateTime.now();
  // UTC days are all 24 h, so clock changes don't shift the difference.
  final today = DateTime.utc(ref.year, ref.month, ref.day);
  final day = DateTime.utc(d.year, d.month, d.day);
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
