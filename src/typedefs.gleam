import glearray

pub type Bitboard =
  Int

pub const pawn_w = 0

pub const knight_w = 1

pub const bishop_w = 2

pub const rook_w = 3

pub const queen_w = 4

pub const king_w = 5

pub const pawn_b = 6

pub const knight_b = 7

pub const bishop_b = 8

pub const rook_b = 9

pub const queen_b = 10

pub const king_b = 11

pub const board_b = 12

pub const board_w = 13

pub const game_board = 14

pub type Board {
  Board(bitboards: glearray.Array(Bitboard), turn: Side)
}

/// A move is reprensented as a from and a to which are 6 bit integers (0-63) and they also can be represented with a 12 bit integer if you want to use one single variable.
pub type Move {
  Move(from: Int, to: Int, side: Side)
}

pub type Side {
  White
  Black
}
