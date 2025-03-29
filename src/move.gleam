import board
import gleam/int
import gleam/io
import gleam/list
import gleam/result
import glearray
import typedefs.{type Bitboard, type Board, type Move, type Side}

const gh_file: Bitboard = 0xfcfcfcfcfcfcfcfc

const ab_file: Bitboard = 0x3f3f3f3f3f3f3f3f

const a_file: Bitboard = 0x7f7f7f7f7f7f7f7f

const h_file: Bitboard = 0xfefefefefefefefe

pub fn make_move(bitboard: Bitboard, move: Move) -> Bitboard {
  let from_mask = shift_left_64(1, move.from) |> int.bitwise_not()
  let to_mask = shift_left_64(1, move.to)

  bitboard
  |> int.bitwise_and(from_mask)
  |> int.bitwise_or(to_mask)
}

pub fn is_legal(board: Board, move_in: Move) {
  let piece_type = get_piece_type(board, move_in.from)
  case piece_type {
    1 ->
      // check if the move is in the generate moves for the knight in this case
      generate_knight_moves()
      |> glearray.get(move_in.from)
      |> result.unwrap(0)
      |> board.pretty_print()
      |> are_overlapping(shift_left_64(1, move_in.to))
    _ -> todo
  }
}

fn get_piece_type(board: Board, position: Bitboard) -> Int {
  case
    list.range(0, 11)
    |> list.filter(fn(e) {
      are_overlapping(
        shift_left_64(1, position),
        board.bitboards |> glearray.get(e) |> result.unwrap(0),
      )
    })
    |> list.first()
  {
    Error(_) -> todo
    Ok(value) -> value
  }
}

/// Generates all possible moves for a knight
pub fn generate_knight_moves() -> glearray.Array(Bitboard) {
  list.range(0, 63)
  |> list.map(generate_knight_move)
  |> glearray.from_list()
}

/// Generates a bitboard with the possible moves of a knight 
/// given a position on the board, from 0 to 63
pub fn generate_knight_move(position pos: Int) -> Bitboard {
  let bitboard = int.bitwise_shift_left(1, pos)

  let left_up = int.bitwise_and(shift_left_64(bitboard, 10), gh_file)
  let left_down = int.bitwise_and(shift_right_64(bitboard, 6), gh_file)
  let right_up = int.bitwise_and(shift_left_64(bitboard, 6), ab_file)
  let right_down = int.bitwise_and(shift_right_64(bitboard, 10), ab_file)

  let up_left = int.bitwise_and(shift_left_64(bitboard, 17), h_file)
  let up_right = int.bitwise_and(shift_left_64(bitboard, 15), a_file)
  let down_left = int.bitwise_and(shift_right_64(bitboard, 15), h_file)
  let down_right = int.bitwise_and(shift_right_64(bitboard, 17), a_file)

  int.bitwise_or(left_up, left_down)
  |> int.bitwise_or(right_up)
  |> int.bitwise_or(right_down)
  |> int.bitwise_or(up_left)
  |> int.bitwise_or(up_right)
  |> int.bitwise_or(down_left)
  |> int.bitwise_or(down_right)
}

fn shift_left_64(bitboard: Bitboard, shift: Int) -> Bitboard {
  int.bitwise_shift_left(bitboard, shift) |> to_64_bit()
}

fn shift_right_64(bitboard: Bitboard, shift: Int) -> Bitboard {
  int.bitwise_shift_right(bitboard, shift) |> to_64_bit()
}

fn to_64_bit(bitboard: Bitboard) -> Bitboard {
  int.bitwise_and(bitboard, 0xFFFFFFFFFFFFFFFF)
}

fn are_overlapping(a: Bitboard, b: Bitboard) -> Bool {
  int.bitwise_and(a, b) != 0
}
