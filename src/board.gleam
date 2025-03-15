import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam/string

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

pub fn init() {
  Board(
    pawn_w: 0,
    knight_w: 0,
    bishop_w: 0,
    rook_w: 0,
    queen_w: 0,
    king_w: 0,
    pawn_b: 0,
    knight_b: 0,
    bishop_b: 0,
    rook_b: 0,
    queen_b: 0,
    king_b: 0,
    turn: 0,
  )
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

fn maybe_add_h_padding(rank: List(Bitboard)) -> List(Bitboard) {
  case rank |> list.length() {
    8 -> rank
    num -> list.append(rank, list.repeat(0, 8 - num))
  }
}
