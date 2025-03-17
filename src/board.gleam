import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam/string
import typedefs.{type Bitboard, type Board, type Side}

pub fn init() {
  typedefs.Board(
    pawn_w: 0x000000000000FF00,
    knight_w: 0x0000000000000042,
    bishop_w: 0x0000000000000024,
    rook_w: 0x0000000000000081,
    queen_w: 0x0000000000000008,
    king_w: 0x0000000000000010,
    pawn_b: 0x00FF000000000000,
    knight_b: 0x4200000000000000,
    bishop_b: 0x2400000000000000,
    rook_b: 0x8100000000000000,
    queen_b: 0x0800000000000000,
    king_b: 0x1000000000000000,
    turn: 0,
  )
}

pub fn get_side_bitboard(board: Board, side: Side) -> Bitboard {
  case side {
    typedefs.Black ->
      int.bitwise_or(board.pawn_b, board.knight_b)
      |> int.bitwise_or(board.bishop_b)
      |> int.bitwise_or(board.rook_b)
      |> int.bitwise_or(board.queen_b)
      |> int.bitwise_or(board.king_b)

    typedefs.White ->
      int.bitwise_or(board.pawn_w, board.knight_w)
      |> int.bitwise_or(board.bishop_w)
      |> int.bitwise_or(board.rook_w)
      |> int.bitwise_or(board.queen_w)
      |> int.bitwise_or(board.king_w)
  }
}

pub fn is_occupied(bitboard: Bitboard, square: Int) -> Bool {
  let square_bitboard: Bitboard = int.bitwise_shift_left(1, square)
  int.bitwise_and(bitboard, square_bitboard) != 0
}

pub fn print_game(board: Board) -> Bitboard {
  int.bitwise_or(board.pawn_w, board.knight_w)
  |> int.bitwise_or(board.bishop_w)
  |> int.bitwise_or(board.rook_w)
  |> int.bitwise_or(board.queen_w)
  |> int.bitwise_or(board.king_w)
  |> int.bitwise_or(board.pawn_b)
  |> int.bitwise_or(board.knight_b)
  |> int.bitwise_or(board.bishop_b)
  |> int.bitwise_or(board.rook_b)
  |> int.bitwise_or(board.queen_b)
  |> int.bitwise_or(board.king_b)
  |> pretty_print()
}

pub fn pretty_print(bitboard: Bitboard) -> Bitboard {
  let bits = result.unwrap(int.digits(bitboard, 2), [0])
  case list.length(bits) {
    64 -> bits
    num ->
      list.repeat(0, 64 - num)
      |> list.append(bits)
  }
  |> list.sized_chunk(into: 8)
  |> list.map(fn(rank) {
    rank
    |> maybe_add_h_padding()
    |> list.map(int.to_string)
    |> string.join(" ")
  })
  |> list.each(io.println)
  io.println("")

  bitboard
}

pub fn are_overlapping(a: Bitboard, b: Bitboard) -> Bool {
  int.bitwise_and(a, b) != 0
}

fn maybe_add_h_padding(rank: List(Bitboard)) -> List(Bitboard) {
  case rank |> list.length() {
    8 -> rank
    num -> list.append(rank, list.repeat(0, 8 - num))
  }
}
