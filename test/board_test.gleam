import board
import gleam/result
import glearray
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

pub fn init_test() {
  let board = board.init()

  // last to rank
  board.bitboards
  |> glearray.get(typedefs.board_b)
  |> result.unwrap(0)
  |> should.equal(18_446_462_598_732_840_960)

  // first two rank
  board.bitboards
  |> glearray.get(typedefs.board_w)
  |> result.unwrap(0)
  |> should.equal(65_535)

  // first and last two rank
  board.bitboards
  |> glearray.get(typedefs.game_board)
  |> result.unwrap(0)
  |> should.equal(18_446_462_598_732_906_495)
}
