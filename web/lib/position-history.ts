// Analyzed positions saved in this browser. Port of mobile/lib/position_history.dart.
import { Chess } from "chess.js";
import { numberedMoves, outcome, positionFen } from "./position-setup.ts";

const KEY = "hindsight:positions";
export const MAX_POSITIONS = 100;

type Entry = { fen: string; moves: string[]; time: number };
export type SavedPosition = Entry & { id: string; finalFen: string; sans: string[]; rawFen?: string; rawMoves?: string[] };
type ParsedEntry = Omit<SavedPosition, "time">;
const entryCache = new Map<string, ParsedEntry | null>();

/** Replays UCI moves from `start`, stopping at the first illegal one. `fens` begins with `start`. */
export function replayLine(start: string, ucis: string[]) {
  const chess = new Chess(start);
  const line = { fens: [start], sans: [] as string[], ucis: [] as string[] };
  for (const uci of ucis) {
    try {
      line.sans.push(chess.move({ from: uci.slice(0, 2), to: uci.slice(2, 4), promotion: uci[4] }).san);
    } catch {
      break;
    }
    line.fens.push(chess.fen());
    line.ucis.push(uci);
  }
  return line;
}

const listeners = new Set<() => void>();

/** For useSyncExternalStore: fires on writes here and in other tabs. */
export function subscribePositions(changed: () => void) {
  listeners.add(changed);
  window.addEventListener("storage", changed);
  return () => {
    listeners.delete(changed);
    window.removeEventListener("storage", changed);
  };
}

export function readRaw(): string {
  try {
    return localStorage.getItem(KEY) ?? "";
  } catch {
    return "";
  }
}

function entries(raw = readRaw()): Entry[] {
  try {
    const list: unknown = JSON.parse(raw);
    return Array.isArray(list)
      ? list.filter(
          (e): e is Entry =>
            typeof e?.fen === "string" && Array.isArray(e.moves) && e.moves.every((m: unknown) => typeof m === "string") && Number.isFinite(e.time),
        )
      : [];
  } catch {
    return [];
  }
}

function write(list: Entry[]) {
  try {
    localStorage.setItem(KEY, JSON.stringify(list.slice(0, MAX_POSITIONS).map(({ fen, moves, time }) => ({ fen, moves, time }))));
  } catch {} // full or blocked storage: history is optional
  listeners.forEach((changed) => changed());
}

/** Valid saved positions, newest first; corrupt ones are skipped and lines cut at the first illegal move. */
export function loadPositions(raw?: string): SavedPosition[] {
  if (entryCache.size > MAX_POSITIONS * 2) entryCache.clear();
  return entries(raw)
    .slice(0, MAX_POSITIONS)
    .flatMap((e) => {
      const rawKey = `${e.fen}|${e.moves.join(",")}`;
      let parsed = entryCache.get(rawKey);
      if (parsed === undefined) {
        const { fen } = positionFen(e.fen);
        if (!fen) {
          parsed = null;
        } else {
          const line = replayLine(fen, e.moves);
          parsed = { fen, moves: line.ucis, id: rawKey, finalFen: line.fens[line.fens.length - 1], sans: line.sans, rawFen: e.fen, rawMoves: e.moves };
        }
        entryCache.set(rawKey, parsed);
      }
      return parsed ? [{ ...parsed, time: e.time }] : [];
    });
}

const startsWith = (line: string[], prefix: string[]) => prefix.length <= line.length && prefix.every((m, i) => line[i] === m);
const same = (a: string[], b: string[]) => a.length === b.length && startsWith(a, b);

/**
 * Saves `fen` + `moves` at the top. `replaces` is what this session saved last: that entry is updated even if
 * a branch changed the line. If another entry equals or extends `moves`, it moves to the top instead and null
 * is returned, so a later move never overwrites it. Otherwise shorter lines that `moves` extends are dropped.
 */
export function savePosition(fen: string, moves: string[], replaces?: string[] | null, time = Date.now()): string[] | null {
  const start = positionFen(fen).fen;
  if (!start) return null;
  let list = entries();
  const own = replaces ? list.findIndex((e) => e.fen === start && same(e.moves, replaces)) : -1;
  if (own >= 0) list.splice(own, 1);
  const other = list.findIndex((e) => e.fen === start && startsWith(e.moves, moves));
  if (other >= 0) {
    const [kept] = list.splice(other, 1);
    write([{ ...kept, time }, ...list]);
    return null;
  }
  list = list.filter((e) => !(e.fen === start && startsWith(moves, e.moves)));
  write([{ fen: start, moves, time }, ...list]);
  return moves;
}

export function deletePosition(entry: SavedPosition) {
  const matchFen = entry.rawFen ?? entry.fen;
  const matchMoves = entry.rawMoves ?? entry.moves;
  write(entries().filter((e) => !(e.fen === matchFen && same(e.moves, matchMoves))));
}

/** Undo: puts a deleted entry back where its time belongs. */
export function restorePosition({ fen, moves, time }: SavedPosition) {
  const list = entries().filter((e) => !(e.fen === fen && same(e.moves, moves)));
  const at = list.findIndex((e) => e.time < time);
  list.splice(at < 0 ? list.length : at, 0, { fen, moves, time });
  write(list);
}

/** "Today 14:05", "Yesterday", "25 Dec" or "25 Dec 2025". */
export function formatPositionDate(time: number, now = new Date()): string {
  const d = new Date(time);
  const day = (x: Date) => Date.UTC(x.getFullYear(), x.getMonth(), x.getDate()) / 86_400_000;
  const ago = day(now) - day(d);
  if (ago === 0) return `Today ${d.toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit" })}`;
  if (ago === 1) return "Yesterday";
  return d.toLocaleDateString("en-GB", { day: "numeric", month: "short", year: d.getFullYear() === now.getFullYear() ? undefined : "numeric" });
}

export const stateLabel = (fen: string) => outcome(fen)?.split(".")[0] ?? `${fen.split(" ")[1] === "b" ? "Black" : "White"} to move`;

/** Every word of the query must appear in the entry's state, moves, date or starting FEN. */
export function searchPositions(list: SavedPosition[], query: string): SavedPosition[] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) return list;
  return list.filter((e) => {
    const text = [stateLabel(e.finalFen), ...numberedMoves(e.fen, e.sans), formatPositionDate(e.time), e.fen].join(" ").toLowerCase();
    return words.every((w) => text.includes(w));
  });
}
