import bitboard
import board.{type Board}
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import square.{type Square}
import typedefs.{type Move, type PieceKind, type Side}

/// Static score in centipawns from the perspective of the side to move.
pub fn evaluate(position: Board) -> Int {
  let side = board.turn(position)
  evaluate_side(position, side)
  - evaluate_side(position, typedefs.opposite(side))
}

fn evaluate_side(position: Board, side: Side) -> Int {
  list.fold(board.kinds, 0, fn(score, kind) {
    board.pieces(position, side, kind)
    |> bitboard.squares
    |> list.fold(score, fn(score, at) { score + piece_score(kind, at, side) })
  })
}

/// Updates the static score from the pieces affected by the move.
pub fn after_move(
  position: Board,
  score: Int,
  move: Move,
  kind: PieceKind,
) -> Int {
  let side = board.turn(position)
  let enemy = typedefs.opposite(side)
  let placed_kind = case move.promotion {
    Some(promotion) -> typedefs.promoted_kind(promotion)
    None -> kind
  }
  let source = piece_score(kind, move.from, side)
  let destination = piece_score(placed_kind, move.to, side)
  let captured_at = board.capture_square(position, move, kind)
  let captured = case board.piece_kind_at(position, enemy, captured_at) {
    Ok(victim) -> piece_score(victim, captured_at, enemy)
    Error(_) -> 0
  }
  let rook = case board.castling_wing(move, kind) {
    Some(wing) -> {
      let castle = board.castle(side, wing)
      piece_score(typedefs.Rook, castle.across, side)
      - piece_score(typedefs.Rook, castle.rook, side)
    }
    None -> 0
  }
  0 - { score + destination - source + captured + rook }
}

fn piece_score(kind: PieceKind, at: Square, side: Side) -> Int {
  let file = square.file(at)
  let rank = case side {
    typedefs.White -> square.rank(at)
    typedefs.Black -> 7 - square.rank(at)
  }
  let file_centre = int.min(file, 7 - file)
  let centre = file_centre + int.min(rank, 7 - rank)
  let placement = case kind {
    typedefs.Pawn -> 8 * rank + 6 * file_centre
    typedefs.Knight -> 10 * centre
    typedefs.Bishop -> 5 * centre
    typedefs.Rook -> 4 * rank
    typedefs.Queen -> 2 * centre
    typedefs.King -> 0 - 4 * centre
  }
  piece_value(kind) + placement
}

pub fn piece_value(kind: PieceKind) -> Int {
  case kind {
    typedefs.Pawn -> 100
    typedefs.Knight -> 320
    typedefs.Bishop -> 330
    typedefs.Rook -> 500
    typedefs.Queen -> 900
    typedefs.King -> 0
  }
}
