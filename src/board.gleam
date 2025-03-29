import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam/string
import glearray
import typedefs.{type Bitboard, type Board, type Side}

pub fn init() {
  typedefs.Board(
    [
      0x000000000000FF00, 0x0000000000000042, 0x0000000000000024,
      0x0000000000000081, 0x0000000000000008, 0x0000000000000010,
      0x00FF000000000000, 0x4200000000000000, 0x2400000000000000,
      0x8100000000000000, 0x0800000000000000, 0x1000000000000000,
      0xffff000000000000, 0xffff, 0xffff00000000ffff,
    ]
      |> glearray.from_list(),
    typedefs.White,
  )
}

pub fn get_side_bitboard(board: Board, side: Side) -> Bitboard {
  case side {
    typedefs.Black ->
      list.range(typedefs.pawn_b, typedefs.king_b)
      |> list.fold(0, fn(acc, i) {
        glearray.get(board.bitboards, i)
        |> result.unwrap(0)
        |> int.bitwise_or(acc)
      })

    typedefs.White ->
      list.range(typedefs.pawn_w, typedefs.king_w)
      |> list.fold(0, fn(acc, i) {
        glearray.get(board.bitboards, i)
        |> result.unwrap(0)
        |> int.bitwise_or(acc)
      })
  }
}

pub fn is_occupied(bitboard: Bitboard, square: Int) -> Bool {
  let square_bitboard: Bitboard = int.bitwise_shift_left(1, square)
  int.bitwise_and(bitboard, square_bitboard) != 0
}

pub fn print_game(board: Board) -> Bitboard {
  list.range(typedefs.pawn_w, typedefs.king_b)
  |> list.fold(0, fn(acc, i) {
    glearray.get(board.bitboards, i)
    |> result.unwrap(0)
    |> int.bitwise_or(acc)
  })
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

fn maybe_add_h_padding(rank: List(Bitboard)) -> List(Bitboard) {
  case rank |> list.length() {
    8 -> rank
    num -> list.append(rank, list.repeat(0, 8 - num))
  }
}
