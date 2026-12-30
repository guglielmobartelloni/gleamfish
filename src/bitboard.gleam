import gleam/int
import square.{type Square}

/// A 64-bit unsigned set of squares.
pub opaque type Bitboard {
  Bitboard(Int)
}

const mask = 0xFFFFFFFFFFFFFFFF

/// Retains the low 64 bits, including for negative integers.
pub fn from_int(bits: Int) -> Bitboard {
  Bitboard(int.bitwise_and(bits, mask))
}

pub fn to_int(board: Bitboard) -> Int {
  let Bitboard(bits) = board
  bits
}

pub fn empty() -> Bitboard {
  Bitboard(0)
}

fn square_mask(square: Square) -> Int {
  int.bitwise_shift_left(1, square.to_int(square))
}

pub fn singleton(square: Square) -> Bitboard {
  Bitboard(square_mask(square))
}

pub fn contains(board: Bitboard, square: Square) -> Bool {
  int.bitwise_and(to_int(board), square_mask(square)) != 0
}

pub fn union(a: Bitboard, b: Bitboard) -> Bitboard {
  Bitboard(int.bitwise_or(to_int(a), to_int(b)))
}

pub fn intersection(a: Bitboard, b: Bitboard) -> Bitboard {
  Bitboard(int.bitwise_and(to_int(a), to_int(b)))
}

pub fn complement(board: Bitboard) -> Bitboard {
  from_int(int.bitwise_not(to_int(board)))
}

pub fn difference(a: Bitboard, b: Bitboard) -> Bitboard {
  intersection(a, complement(b))
}

/// Distances outside 0..63 return an empty board.
pub fn shift_left(board: Bitboard, distance: Int) -> Bitboard {
  case distance >= 0 && distance < 64 {
    True -> from_int(int.bitwise_shift_left(to_int(board), distance))
    False -> empty()
  }
}

/// Distances outside 0..63 return an empty board.
pub fn shift_right(board: Bitboard, distance: Int) -> Bitboard {
  case distance >= 0 && distance < 64 {
    True -> Bitboard(int.bitwise_shift_right(to_int(board), distance))
    False -> empty()
  }
}

pub fn squares(board: Bitboard) -> List(Square) {
  collect_squares(to_int(board))
}

fn collect_squares(bits: Int) -> List(Square) {
  case bits {
    0 -> []
    _ -> {
      let remaining = int.bitwise_and(bits, bits - 1)
      let lowest = bits - remaining
      let position = bit_index(lowest, 0, 32)
      let assert Ok(square) = square.from_int(position)
      [square, ..collect_squares(remaining)]
    }
  }
}

fn bit_index(bits: Int, index: Int, step: Int) -> Int {
  case step {
    0 -> index
    _ -> {
      let upper = int.bitwise_shift_right(bits, step)
      case upper {
        0 -> bit_index(bits, index, step / 2)
        _ -> bit_index(upper, index + step, step / 2)
      }
    }
  }
}

pub fn first(board: Bitboard) -> Result(Square, Nil) {
  let bits = to_int(board)
  case bits {
    0 -> Error(Nil)
    _ -> square.from_int(bit_index(int.bitwise_and(bits, 0 - bits), 0, 32))
  }
}
