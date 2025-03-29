import board
import gleam/result
import glearray
import gleeunit
import gleeunit/should
import move
import typedefs

pub fn main() {
  gleeunit.main()
}

// gleeunit test functions end in `_test`
pub fn make_move_test() {
  let board = board.init()

  board.bitboards
  |> glearray.get(typedefs.game_board)
  |> result.unwrap(0)
  |> move.make_move(typedefs.Move(from: 2, to: 17, side: typedefs.White))
  |> board.pretty_print()
  |> should.equal(
    0b1111111111111111000000000000000000000000000000101111111111111011,
  )
}

pub fn is_legal_test() {
  board.init()
  //trying to move the knight to F3 position
  |> move.is_legal(typedefs.Move(from: 1, to: 18, side: typedefs.White))
  |> should.be_true()
}
