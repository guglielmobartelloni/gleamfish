import board
import gleeunit
import gleeunit/should
import typedefs

pub fn main() {
  gleeunit.main()
}

// gleeunit test functions end in `_test`
pub fn is_occupied_test() {
  let board = board.init()

  board.get_side_bitboard(board, typedefs.White)
  |> board.is_occupied(2)
  |> should.be_true()

  board.get_side_bitboard(board, typedefs.White)
  |> board.is_occupied(37)
  |> should.be_false()
}
