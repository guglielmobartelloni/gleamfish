import board
import gleam/result
import glearray
import move

pub fn main() {
  let my_board = board.init()
  board.print_game(my_board)

  move.generate_knight_move(position: 63)
  |> board.pretty_print()

  move.generate_knight_moves()
  |> glearray.get(63)
  |> result.unwrap(0)
  |> board.pretty_print()
}
