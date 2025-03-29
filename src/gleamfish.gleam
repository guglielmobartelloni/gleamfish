import board
import move
import typedefs

pub fn main() {
  let my_board = board.init()
  board.print_game(my_board)

  let _move = typedefs.Move(from: 2, to: 17, side: typedefs.Black)
}
