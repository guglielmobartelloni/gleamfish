import bitboard
import board
import gleam/list
import gleeunit/should
import square
import typedefs

fn sq(index: Int) -> square.Square {
  let assert Ok(value) = square.from_int(index)
  value
}

pub fn square_bounds_test() {
  square.from_int(-1) |> should.equal(Error(Nil))
  square.from_int(64) |> should.equal(Error(Nil))
  square.to_int(sq(0)) |> should.equal(0)
  square.to_int(sq(63)) |> should.equal(63)
}

pub fn bitboard_boundaries_test() {
  bitboard.singleton(sq(63))
  |> bitboard.to_int
  |> should.equal(0x8000000000000000)
  bitboard.from_int(-1) |> bitboard.to_int |> should.equal(0xFFFFFFFFFFFFFFFF)
  bitboard.complement(bitboard.empty())
  |> bitboard.to_int
  |> should.equal(0xFFFFFFFFFFFFFFFF)
  bitboard.shift_left(bitboard.singleton(sq(63)), 1)
  |> should.equal(bitboard.empty())
  bitboard.shift_right(bitboard.singleton(sq(63)), 63)
  |> bitboard.to_int
  |> should.equal(1)
  bitboard.shift_left(bitboard.singleton(sq(0)), 64)
  |> should.equal(bitboard.empty())
  bitboard.shift_right(bitboard.singleton(sq(0)), -1)
  |> should.equal(bitboard.empty())
  bitboard.shift_left(bitboard.singleton(sq(0)), 1_000_000_000)
  |> should.equal(bitboard.empty())
}

pub fn bitboard_iteration_preserves_all_64_squares_test() {
  let expected = list.map(list.range(0, 63), sq)
  let all = bitboard.complement(bitboard.empty())
  bitboard.squares(all) |> should.equal(expected)
  bitboard.fold_squares(all, [], fn(squares, at) { [at, ..squares] })
  |> list.reverse
  |> should.equal(expected)
  list.each(expected, fn(at) {
    let mask = bitboard.singleton(at)
    bitboard.first(mask) |> should.equal(Ok(at))
    bitboard.any_square(mask, fn(candidate) { candidate == at })
    |> should.be_true()
  })
}

pub fn init_occupancy_test() {
  let position = board.init()
  board.turn(position) |> should.equal(typedefs.White)
  board.get_side_bitboard(position, typedefs.White)
  |> bitboard.to_int
  |> should.equal(0xFFFF)
  board.get_side_bitboard(position, typedefs.Black)
  |> bitboard.to_int
  |> should.equal(0xFFFF000000000000)
  board.occupancy(position)
  |> bitboard.to_int
  |> should.equal(0xFFFF00000000FFFF)
  board.pieces(position, typedefs.White, typedefs.Knight)
  |> bitboard.to_int
  |> should.equal(0x42)
  board.piece_at(position, sq(1))
  |> should.equal(Ok(typedefs.Piece(typedefs.White, typedefs.Knight)))
  board.piece_at(position, sq(20)) |> should.equal(Error(Nil))
}
