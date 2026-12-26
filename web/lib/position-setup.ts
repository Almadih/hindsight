// FEN reading and legality for /position. Port of mobile/lib/position_setup.dart.
import { Chess, type Square } from "chess.js";

export type Setup = {
  /** FEN piece placement, ranks 8 to 1. */
  placement: string;
  turn: "w" | "b";
  /** Subset of "KQkq", or "" for none. */
  castling: string;
  ep: string;
  half: number;
  full: number;
};

export const START_SETUP: Setup = { placement: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR", turn: "w", castling: "KQkq", ep: "-", half: 0, full: 1 };
export const EMPTY_SETUP: Setup = { placement: "8/8/8/8/8/8/8/8", turn: "w", castling: "", ep: "-", half: 0, full: 1 };

/** Square name to FEN piece letter. */
export function pieceMap(placement: string): Map<string, string> {
  const map = new Map<string, string>();
  placement.split("/").forEach((rank, r) => {
    let file = 0;
    for (const c of rank) {
      if (c >= "1" && c <= "8") file += Number(c);
      else map.set("abcdefgh"[file++] + (8 - r), c);
    }
  });
  return map;
}

export function placementOf(map: Map<string, string>): string {
  return [8, 7, 6, 5, 4, 3, 2, 1]
    .map((r) => [..."abcdefgh"].map((f) => map.get(f + r) ?? "1").join("").replace(/1+/g, (run) => String(run.length)))
    .join("/");
}

const CASTLES = [
  ["K", "e1", "h1", "K", "R"],
  ["Q", "e1", "a1", "K", "R"],
  ["k", "e8", "h8", "k", "r"],
  ["q", "e8", "a8", "k", "r"],
] as const;

/** The castling rights the pieces on their home squares allow. */
export function homeCastling(placement: string): string {
  const map = pieceMap(placement);
  return CASTLES.filter(([, king, rook, k, r]) => map.get(king) === k && map.get(rook) === r)
    .map(([right]) => right)
    .join("");
}

const onlyHome = (castling: string, placement: string) => [...homeCastling(placement)].filter((c) => castling.includes(c)).join("");

export const setupFen = (s: Setup) => `${s.placement} ${s.turn} ${s.castling || "-"} ${s.ep} ${s.half} ${s.full}`;

/** Reads a FEN without judging whether the position is legal; null if unreadable. Impossible castling and en passant are dropped. */
export function readSetup(text: string): Setup | null {
  const [placement, turn = "w", castling = "-", ep = "-", half = "0", full = "1", ...rest] = text.trim().split(/[\s_]+/);
  const ranks = (placement ?? "").split("/");
  const eight = (rank: string) => /^[pnbrqkPNBRQK1-8]+$/.test(rank) && [...rank].reduce((n, c) => n + (Number(c) || 1), 0) === 8;
  if (rest.length || ranks.length !== 8 || !ranks.every(eight)) return null;
  if (!/^[wb]$/.test(turn) || !/^(-|[KQkq]+)$/.test(castling) || !/^(-|[a-h][36])$/.test(ep) || !/^\d{1,4}$/.test(half) || !/^\d{1,4}$/.test(full)) return null;

  const map = pieceMap(placement);
  const white = turn === "w";
  const file = ep[0];
  // The pawn that just advanced two squares must be there, with both squares it crossed empty.
  const epFits =
    ep !== "-" &&
    ep[1] === (white ? "6" : "3") &&
    map.get(file + (white ? 5 : 4)) === (white ? "p" : "P") &&
    !map.has(ep) &&
    !map.has(file + (white ? 7 : 2));
  const canon = placementOf(map); // "44" becomes "8"
  return { placement: canon, turn: turn as "w" | "b", castling: onlyHome(castling, canon), ep: epFits ? ep : "-", half: Number(half), full: Math.max(1, Number(full)) };
}

/** A board or side-to-move edit: en passant and the move counters no longer apply. */
export function editSetup(s: Setup, change: { placement?: string; turn?: "w" | "b" }): Setup {
  const placement = change.placement ?? s.placement;
  return { placement, turn: change.turn ?? s.turn, castling: onlyHome(s.castling, placement), ep: "-", half: 0, full: 1 };
}

/** The normalised six-field FEN of `text`, or a short reason it can't be analysed. Stockfish can hang on the rest. */
export function positionFen(text: string): { fen: string; error?: undefined } | { fen?: undefined; error: string } {
  const setup = readSetup(text);
  if (!setup) return { error: "That isn’t a readable chess FEN." };
  const pieces = [...pieceMap(setup.placement)];
  if (!pieces.length) return { error: "The board is empty." };
  for (const [name, color] of [["White", "w"], ["Black", "b"]] as const) {
    const mine = pieces.map(([, p]) => p).filter((p) => (p === p.toUpperCase()) === (color === "w"));
    const count = (role: string) => mine.filter((p) => p.toLowerCase() === role).length;
    if (count("k") === 0) return { error: `${name} needs a king.` };
    if (count("k") > 1) return { error: `${name} has more than one king.` };
    if (count("p") > 8) return { error: `${name} has more than 8 pawns.` };
    if (mine.length > 16) return { error: `${name} has more than 16 pieces.` };
    const promoted = Math.max(0, count("q") - 1) + ["r", "b", "n"].reduce((n, r) => n + Math.max(0, count(r) - 2), 0);
    if (promoted > 8 - count("p")) return { error: `${name} has too many promoted pieces for its pawns.` };
  }
  if (pieces.some(([sq, p]) => p.toLowerCase() === "p" && (sq[1] === "1" || sq[1] === "8"))) return { error: "Pawns can’t stand on the first or last rank." };

  const fen = setupFen({ ...setup, half: 0 }); // Puzzles ignore the 50-move rule.
  try {
    const chess = new Chess(fen);
    const other = setup.turn === "w" ? "b" : "w";
    const kingOf = (c: string) => pieces.find(([, p]) => p === (c === "w" ? "K" : "k"))![0] as Square;
    if (chess.isAttacked(kingOf(other), setup.turn)) return { error: `${other === "w" ? "White" : "Black"} is in check, so it must be their turn.` };
    if (chess.attackers(kingOf(setup.turn), other).length > 2) return { error: "That check could not happen in a real game." };
    return { fen: chess.fen() };
  } catch {
    return { error: "That isn’t a standard chess position." };
  }
}

/** ["1. e4", "e5", "2. Nf3"] for a line starting at `fen`. */
export function numberedMoves(fen: string, sans: string[]): string[] {
  const parts = fen.split(" ");
  const offset = parts[1] === "b" ? 1 : 0;
  return sans.map((san, i) => {
    const n = Number(parts[5] ?? 1) + Math.floor((i + offset) / 2);
    return (i + offset) % 2 === 0 ? `${n}. ${san}` : i === 0 ? `${n}… ${san}` : san;
  });
}

export function outcome(fen: string): string | null {
  const chess = new Chess(fen);
  if (chess.isCheckmate()) return `Checkmate. ${chess.turn() === "w" ? "Black" : "White"} wins.`;
  if (chess.isStalemate()) return "Stalemate. It’s a draw.";
  return chess.isInsufficientMaterial() ? "Draw: insufficient material." : null;
}
