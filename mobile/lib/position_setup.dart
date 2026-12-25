import 'package:dartchess/dartchess.dart';

/// Castling rights (rook squares) that [board] can have: king and rook on their home squares.
SquareSet homeCastling(Board board) {
  var rights = SquareSet.empty;
  for (final (side, king, rooks) in const [
    (Side.white, Square.e1, [Square.a1, Square.h1]),
    (Side.black, Square.e8, [Square.a8, Square.h8]),
  ]) {
    if (board.pieceAt(king) != Piece(color: side, role: Role.king)) continue;
    for (final rook in rooks) {
      if (board.pieceAt(rook) == Piece(color: side, role: Role.rook)) rights = rights.withSquare(rook);
    }
  }
  return rights;
}

/// Reads a standard-chess FEN without judging whether the position is legal; null if unreadable.
/// Castling rights that don't fit the board are dropped.
Setup? readSetup(String text) {
  final fen = text.trim();
  // dartchess accepts short or oddly spelled boards, pockets and promoted markers: require 8 full ranks.
  final ranks = fen.split(RegExp(r'[\s_]+')).first.split('/');
  if (ranks.length != 8) return null;
  for (final rank in ranks) {
    if (!RegExp(r'^[pnbrqkPNBRQK1-8]+$').hasMatch(rank)) return null;
    if (rank.split('').fold(0, (n, c) => n + (int.tryParse(c) ?? 1)) != 8) return null;
  }
  try {
    final s = Setup.parseFen(fen);
    if (s.remainingChecks != null) return null;
    return Setup(
      board: s.board,
      turn: s.turn,
      castlingRights: s.castlingRights & homeCastling(s.board),
      epSquare: s.epSquare,
      halfmoves: s.halfmoves,
      fullmoves: s.fullmoves,
    );
  } on FenException {
    return null;
  }
}

/// The normalised six-field FEN of [text], or a short reason it can't be analysed.
({String? fen, String? error}) positionFen(String text) {
  ({String? fen, String? error}) no(String why) => (fen: null, error: why);
  final setup = readSetup(text);
  if (setup == null) return no('That isn\'t a readable chess FEN.');
  final board = setup.board;
  if (board.occupied.isEmpty) return no('The board is empty.');
  // Stockfish holds at most 32 pieces and only material a real game could produce.
  for (final side in Side.values) {
    final name = side == Side.white ? 'White' : 'Black';
    int count(Role role) => board.piecesOf(side, role).size;
    if (count(Role.king) == 0) return no('$name needs a king.');
    if (count(Role.king) > 1) return no('$name has more than one king.');
    final pawns = count(Role.pawn);
    if (pawns > 8) return no('$name has more than 8 pawns.');
    if (board.bySide(side).size > 16) return no('$name has more than 16 pieces.');
    var promoted = 0;
    for (final (role, start) in const [(Role.queen, 1), (Role.rook, 2), (Role.bishop, 2), (Role.knight, 2)]) {
      if (count(role) > start) promoted += count(role) - start;
    }
    if (promoted > 8 - pawns) return no('$name has too many promoted pieces for its pawns.');
  }
  try {
    final parts = Chess.fromSetup(setup).fen.split(' ');
    // Puzzles ignore the 50-move rule.
    parts[4] = '0';
    return (fen: parts.join(' '), error: null);
  } on PositionSetupException catch (e) {
    return no(switch (e.cause) {
      IllegalSetupCause.empty => 'The board is empty.',
      IllegalSetupCause.kings => 'Each side needs exactly one king.',
      IllegalSetupCause.oppositeCheck =>
        '${setup.turn == Side.white ? 'Black' : 'White'} is in check, so it must be their turn.',
      IllegalSetupCause.pawnsOnBackrank => 'Pawns can\'t stand on the first or last rank.',
      IllegalSetupCause.impossibleCheck => 'That check could not happen in a real game.',
      IllegalSetupCause.variant => 'That isn\'t a standard chess position.',
    });
  }
}
