import gleam/int
import square.{type Square}

/// A 64-bit unsigned set of squares backed by a BEAM integer.
pub type Bitboard

/// Retains the low 64 bits, including for negative integers.
@external(erlang, "gleamfish_bits_ffi", "low_bits")
pub fn from_int(bits: Int) -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "identity")
pub fn to_int(board: Bitboard) -> Int

@external(erlang, "gleamfish_bits_ffi", "empty")
pub fn empty() -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "square_mask")
pub fn singleton(square: Square) -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "contains")
pub fn contains(board: Bitboard, square: Square) -> Bool

@external(erlang, "erlang", "bor")
pub fn union(a: Bitboard, b: Bitboard) -> Bitboard

@external(erlang, "erlang", "band")
pub fn intersection(a: Bitboard, b: Bitboard) -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "overlaps")
pub fn overlaps(a: Bitboard, b: Bitboard) -> Bool

@external(erlang, "gleamfish_bits_ffi", "count")
pub fn count(board: Bitboard) -> Int

pub fn complement(board: Bitboard) -> Bitboard {
  from_int(int.bitwise_not(to_int(board)))
}

@external(erlang, "gleamfish_bits_ffi", "difference")
pub fn difference(a: Bitboard, b: Bitboard) -> Bitboard

/// Distances outside 0..63 return an empty board.
@external(erlang, "gleamfish_bits_ffi", "shift_left")
pub fn shift_left(board: Bitboard, distance: Int) -> Bitboard

/// Distances outside 0..63 return an empty board.
@external(erlang, "gleamfish_bits_ffi", "shift_right")
pub fn shift_right(board: Bitboard, distance: Int) -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "squares")
pub fn squares(board: Bitboard) -> List(Square)

@external(erlang, "gleamfish_bits_ffi", "first")
pub fn first(board: Bitboard) -> Result(Square, Nil)

/// Folds the set squares in ascending order.
@external(erlang, "gleamfish_bits_ffi", "fold_squares")
pub fn fold_squares(board: Bitboard, acc: a, fold: fn(a, Square) -> a) -> a

@external(erlang, "gleamfish_bits_ffi", "any_square")
pub fn any_square(board: Bitboard, check: fn(Square) -> Bool) -> Bool
