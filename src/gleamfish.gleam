import board
import gleam/int

pub fn main() {
  let my_board = board.init()
  echo my_board

  board.pretty_print(
    0b0000000000000000000000000001000000000000000000000000000000000000,
  )
  |> int.bitwise_shift_left(8)
  |> board.pretty_print()
  |> int.bitwise_shift_left(7)
  |> board.pretty_print()
}
