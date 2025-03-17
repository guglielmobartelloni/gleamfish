import board
import typedefs

pub fn main() {
  let my_board = board.init()
  board.print_game(my_board)

  let _move = typedefs.Move(from: 2, to: 17, side: typedefs.Black)

  echo my_board
    |> board.get_side_bitboard(typedefs.White)
    |> board.pretty_print()
    |> board.is_occupied(37)
}
