import bitboard
import board
import gleam/int
import gleam/list
import gleeunit/should
import move
import square
import typedefs

fn sq(index: Int) -> square.Square {
  let assert Ok(value) = square.from_int(index)
  value
}

pub fn knight_geometry_test() {
  list.each(list.range(0, 63), fn(from) {
    let actual = move.generate_knight_move(sq(from))
    list.each(list.range(0, 63), fn(to) {
      let df = int.absolute_value(from % 8 - to % 8)
      let dr = int.absolute_value(from / 8 - to / 8)
      bitboard.contains(actual, sq(to))
      |> should.equal(df == 1 && dr == 2 || df == 2 && dr == 1)
    })
  })
}

pub fn knight_move_and_relocate_test() {
  let position = board.init()
  let knight_move = typedefs.normal_move(sq(1), sq(18))
  move.is_knight_move(position, knight_move) |> should.be_true()
  move.is_knight_move(position, typedefs.normal_move(sq(2), sq(18)))
  |> should.be_false()
  move.is_knight_move(position, typedefs.normal_move(sq(20), sq(18)))
  |> should.be_false()
  let knights = board.pieces(position, typedefs.White, typedefs.Knight)
  let moved = move.relocate(knights, knight_move)
  bitboard.contains(moved, sq(1)) |> should.be_false()
  bitboard.contains(moved, sq(18)) |> should.be_true()
  move.relocate(knights, typedefs.normal_move(sq(20), sq(18)))
  |> should.equal(knights)
}
