import board.{type Bitboard}
import gleam/int
import gleam/list
import glearray

pub fn generate_knight_moves() -> glearray.Array(Bitboard) {
  list.range(0, 63)
  |> list.map(generate_knight_move)
  |> glearray.from_list()
}

pub fn generate_knight_move(position pos: Int) -> Bitboard {
  let bitboard = int.bitwise_shift_left(1, pos)
  let gh_file: Bitboard = 0xfcfcfcfcfcfcfcfc
  let ab_file: Bitboard = 0x3f3f3f3f3f3f3f3f
  let a_file: Bitboard = 0x7f7f7f7f7f7f7f7f
  let h_file: Bitboard = 0xfefefefefefefefe

  let left_up = int.bitwise_and(shift_left_64(bitboard, 10), gh_file)
  let left_down = int.bitwise_and(shift_right_64(bitboard, 6), gh_file)
  let right_up = int.bitwise_and(shift_left_64(bitboard, 6), ab_file)
  let right_down = int.bitwise_and(shift_right_64(bitboard, 10), ab_file)

  let up_left = int.bitwise_and(shift_left_64(bitboard, 17), h_file)
  let up_right = int.bitwise_and(shift_left_64(bitboard, 15), a_file)
  let down_left = int.bitwise_and(shift_right_64(bitboard, 15), h_file)
  let down_right = int.bitwise_and(shift_right_64(bitboard, 17), a_file)

  int.bitwise_or(left_up, left_down)
  |> int.bitwise_or(right_up)
  |> int.bitwise_or(right_down)
  |> int.bitwise_or(up_left)
  |> int.bitwise_or(up_right)
  |> int.bitwise_or(down_left)
  |> int.bitwise_or(down_right)
}

fn shift_left_64(bitboard: Bitboard, shift: Int) -> Bitboard {
  int.bitwise_shift_left(bitboard, shift) |> to_64_bit()
}

fn shift_right_64(bitboard: Bitboard, shift: Int) -> Bitboard {
  int.bitwise_shift_right(bitboard, shift) |> to_64_bit()
}

fn to_64_bit(bitboard: Bitboard) {
  int.bitwise_and(bitboard, 0xFFFFFFFFFFFFFFFF)
}
