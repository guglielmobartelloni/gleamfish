import gleam/int
import gleam/list

/// A square indexed from a1 (0) to h8 (63), by rank.
pub type Square

@external(erlang, "gleamfish_bits_ffi", "square")
pub fn from_int(index: Int) -> Result(Square, Nil)

@external(erlang, "gleamfish_bits_ffi", "identity")
pub fn to_int(square: Square) -> Int

@external(erlang, "gleamfish_bits_ffi", "file")
pub fn file(square: Square) -> Int

@external(erlang, "gleamfish_bits_ffi", "rank")
pub fn rank(square: Square) -> Int

@external(erlang, "gleamfish_bits_ffi", "offset")
pub fn offset(square: Square, files: Int, ranks: Int) -> Result(Square, Nil)

const files = ["a", "b", "c", "d", "e", "f", "g", "h"]

pub fn to_coordinate(square: Square) -> String {
  let assert Ok(letter) = list.first(list.drop(files, file(square)))
  letter <> int.to_string(rank(square) + 1)
}

pub fn from_coordinate(coordinate: String) -> Result(Square, Nil) {
  case <<coordinate:utf8>> {
    <<letter, number>>
      if letter >= 97 && letter <= 104 && number >= 49 && number <= 56
    -> from_int(8 * { number - 49 } + letter - 97)
    _ -> Error(Nil)
  }
}
