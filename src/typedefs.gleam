pub type Bitboard =
  Int

pub type Board {
  Board(
    pawn_w: Bitboard,
    knight_w: Bitboard,
    bishop_w: Bitboard,
    rook_w: Bitboard,
    queen_w: Bitboard,
    king_w: Bitboard,
    pawn_b: Bitboard,
    knight_b: Bitboard,
    bishop_b: Bitboard,
    rook_b: Bitboard,
    queen_b: Bitboard,
    king_b: Bitboard,
    turn: Int,
  )
}

pub type Move {
  Move(from: Int, to: Int, side: Side)
}

pub type Side {
  White
  Black
}
