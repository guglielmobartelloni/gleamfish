import gleam/int
import gleam/list

/// A square indexed from a1 (0) to h8 (63), by rank.
pub opaque type Square {
  Square(Int)
}

pub fn from_int(index: Int) -> Result(Square, Nil) {
  case index >= 0 && index < 64 {
    True -> Ok(Square(index))
    False -> Error(Nil)
  }
}

pub fn to_int(square: Square) -> Int {
  let Square(index) = square
  index
}

pub fn file(square: Square) -> Int {
  to_int(square) % 8
}

pub fn rank(square: Square) -> Int {
  to_int(square) / 8
}

pub fn offset(square: Square, files: Int, ranks: Int) -> Result(Square, Nil) {
  let x = file(square) + files
  let y = rank(square) + ranks
  case x >= 0 && x < 8 && y >= 0 && y < 8 {
    True -> Ok(Square(8 * y + x))
    False -> Error(Nil)
  }
}

const files = ["a", "b", "c", "d", "e", "f", "g", "h"]

pub fn to_coordinate(square: Square) -> String {
  let assert Ok(letter) = list.first(list.drop(files, file(square)))
  letter <> int.to_string(rank(square) + 1)
}

pub fn from_coordinate(coordinate: String) -> Result(Square, Nil) {
  case <<coordinate:utf8>> {
    <<letter, number>>
      if letter >= 97 && letter <= 104 && number >= 49 && number <= 56
    -> Ok(Square(8 * { number - 49 } + letter - 97))
    _ -> Error(Nil)
  }
}
