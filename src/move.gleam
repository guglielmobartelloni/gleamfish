import bitboard.{type Bitboard}
import board.{type Board}
import gleam/list
import gleam/option.{None, Some}
import glearray
import square.{type Square}
import typedefs.{type Move, type PieceKind, type Side}

/// Relocates a set bit within one mask. An empty source leaves it unchanged.
/// This does not update a position or validate a chess move.
pub fn relocate(bits: Bitboard, move: Move) -> Bitboard {
  case bitboard.contains(bits, move.from) {
    False -> bits
    True ->
      bitboard.union(
        bitboard.difference(bits, bitboard.singleton(move.from)),
        bitboard.singleton(move.to),
      )
  }
}

/// Tests knight geometry only; occupancy, turn and king safety are not checked.
/// Empty squares and non-knights return False.
pub fn is_knight_move(board: Board, move: Move) -> Bool {
  case board.piece_at(board, move.from) {
    Ok(typedefs.Piece(_, typedefs.Knight)) ->
      bitboard.contains(generate_knight_move(move.from), move.to)
    _ -> False
  }
}

pub fn generate_knight_moves() -> glearray.Array(Bitboard) {
  list.range(0, 63)
  |> list.map(fn(index) {
    let assert Ok(square) = square.from_int(index)
    generate_knight_move(square)
  })
  |> glearray.from_list
}

/// Geometric destinations for a knight, without occupancy or legality checks.
pub fn generate_knight_move(position: Square) -> Bitboard {
  let bits = bitboard.singleton(position)
  let without_ab = bitboard.from_int(0xfcfcfcfcfcfcfcfc)
  let without_gh = bitboard.from_int(0x3f3f3f3f3f3f3f3f)
  let without_a = bitboard.from_int(0xfefefefefefefefe)
  let without_h = bitboard.from_int(0x7f7f7f7f7f7f7f7f)
  [
    bitboard.intersection(bitboard.shift_left(bits, 10), without_ab),
    bitboard.intersection(bitboard.shift_right(bits, 6), without_ab),
    bitboard.intersection(bitboard.shift_left(bits, 6), without_gh),
    bitboard.intersection(bitboard.shift_right(bits, 10), without_gh),
    bitboard.intersection(bitboard.shift_left(bits, 17), without_a),
    bitboard.intersection(bitboard.shift_left(bits, 15), without_h),
    bitboard.intersection(bitboard.shift_right(bits, 15), without_a),
    bitboard.intersection(bitboard.shift_right(bits, 17), without_h),
  ]
  |> list.fold(bitboard.empty(), bitboard.union)
}

pub type Child {
  Child(move: Move, position: Board)
}

const diagonals = [#(1, 1), #(1, -1), #(-1, 1), #(-1, -1)]

const orthogonals = [#(1, 0), #(-1, 0), #(0, 1), #(0, -1)]

const neighbours = [
  #(1, 1),
  #(1, -1),
  #(-1, 1),
  #(-1, -1),
  #(1, 0),
  #(-1, 0),
  #(0, 1),
  #(0, -1),
]

pub fn legal_children(position: Board) -> List(Child) {
  let side = board.turn(position)
  let enemy = typedefs.opposite(side)
  let friendly = board.get_side_bitboard(position, side)
  let opponents = board.get_side_bitboard(position, enemy)
  let occupied = bitboard.union(friendly, opponents)
  let enemy_king = board.pieces(position, enemy, typedefs.King)
  let blocked_destinations = bitboard.union(friendly, enemy_king)
  let capturable = bitboard.difference(opponents, enemy_king)

  list.flat_map(board.kinds, fn(kind) {
    board.pieces(position, side, kind)
    |> bitboard.squares
    |> list.flat_map(fn(from) {
      let candidates = case kind {
        typedefs.Pawn -> pawn_moves(position, from, occupied, capturable)
        typedefs.King ->
          list.append(
            regular_moves(from, king_destinations(from), blocked_destinations),
            castle_moves(position, from, occupied),
          )
        _ ->
          regular_moves(
            from,
            destinations(kind, from, occupied),
            blocked_destinations,
          )
      }
      list.filter_map(candidates, fn(candidate) {
        let next = board.play_unchecked(position, candidate, kind)
        case in_check(next, side) {
          True -> Error(Nil)
          False -> Ok(Child(candidate, next))
        }
      })
    })
  })
}

pub fn in_check(position: Board, side: Side) -> Bool {
  let assert Ok(king) =
    bitboard.first(board.pieces(position, side, typedefs.King))
  attacked(position, king, typedefs.opposite(side), board.occupancy(position))
}

fn attacked(
  position: Board,
  target: Square,
  by: Side,
  occupied: Bitboard,
) -> Bool {
  let pawns = board.pieces(position, by, typedefs.Pawn)
  let step = 0 - board.pawn_step(by)
  let knights = board.pieces(position, by, typedefs.Knight)
  let king = board.pieces(position, by, typedefs.King)
  let queens = board.pieces(position, by, typedefs.Queen)
  let diagonal_sliders =
    bitboard.union(queens, board.pieces(position, by, typedefs.Bishop))
  let orthogonal_sliders =
    bitboard.union(queens, board.pieces(position, by, typedefs.Rook))
  on_mask(square.offset(target, -1, step), pawns)
  || on_mask(square.offset(target, 1, step), pawns)
  || bitboard.intersection(generate_knight_move(target), knights)
  != bitboard.empty()
  || list.any(neighbours, fn(delta) {
    on_mask(square.offset(target, delta.0, delta.1), king)
  })
  || ray_attacked(target, diagonals, occupied, diagonal_sliders)
  || ray_attacked(target, orthogonals, occupied, orthogonal_sliders)
}

fn on_mask(at: Result(Square, Nil), bits: Bitboard) -> Bool {
  case at {
    Ok(at) -> bitboard.contains(bits, at)
    Error(_) -> False
  }
}

fn ray_attacked(
  from: Square,
  directions: List(#(Int, Int)),
  occupied: Bitboard,
  attackers: Bitboard,
) -> Bool {
  attackers != bitboard.empty()
  && list.any(directions, fn(delta) {
    on_mask(first_blocker(from, delta, occupied), attackers)
  })
}

fn first_blocker(
  from: Square,
  delta: #(Int, Int),
  occupied: Bitboard,
) -> Result(Square, Nil) {
  case square.offset(from, delta.0, delta.1) {
    Error(_) -> Error(Nil)
    Ok(to) ->
      case bitboard.contains(occupied, to) {
        True -> Ok(to)
        False -> first_blocker(to, delta, occupied)
      }
  }
}

fn regular_moves(
  from: Square,
  targets: List(Square),
  excluded: Bitboard,
) -> List(Move) {
  list.filter_map(targets, fn(to) {
    case bitboard.contains(excluded, to) {
      True -> Error(Nil)
      False -> Ok(typedefs.normal_move(from, to))
    }
  })
}

fn destinations(
  kind: PieceKind,
  from: Square,
  occupied: Bitboard,
) -> List(Square) {
  case kind {
    typedefs.Knight -> bitboard.squares(generate_knight_move(from))
    typedefs.Bishop -> sliding(from, diagonals, occupied)
    typedefs.Rook -> sliding(from, orthogonals, occupied)
    typedefs.Queen -> sliding(from, neighbours, occupied)
    typedefs.Pawn | typedefs.King -> []
  }
}

fn king_destinations(from: Square) -> List(Square) {
  list.filter_map(neighbours, fn(delta) {
    square.offset(from, delta.0, delta.1)
  })
}

fn sliding(
  from: Square,
  directions: List(#(Int, Int)),
  occupied: Bitboard,
) -> List(Square) {
  list.flat_map(directions, fn(delta) { ray(from, delta, occupied) })
}

fn ray(from: Square, delta: #(Int, Int), occupied: Bitboard) -> List(Square) {
  case square.offset(from, delta.0, delta.1) {
    Error(_) -> []
    Ok(to) ->
      case bitboard.contains(occupied, to) {
        True -> [to]
        False -> [to, ..ray(to, delta, occupied)]
      }
  }
}

fn castle_moves(position: Board, from: Square, occupied: Bitboard) -> List(Move) {
  let side = board.turn(position)
  let enemy = typedefs.opposite(side)
  let rooks = board.pieces(position, side, typedefs.Rook)
  list.filter_map([board.KingSide, board.QueenSide], fn(wing) {
    let castle = board.castle(side, wing)
    let valid =
      from == castle.king
      && board.can_castle(position, side, wing)
      && bitboard.contains(rooks, castle.rook)
      && !list.any(castle.clear, bitboard.contains(occupied, _))
      && !attacked(position, from, enemy, occupied)
      && !attacked(
        position,
        castle.across,
        enemy,
        bitboard.difference(occupied, bitboard.singleton(from)),
      )
    case valid {
      True -> Ok(typedefs.normal_move(from, castle.to))
      False -> Error(Nil)
    }
  })
}

fn pawn_moves(
  position: Board,
  from: Square,
  occupied: Bitboard,
  capturable: Bitboard,
) -> List(Move) {
  let side = board.turn(position)
  let step = board.pawn_step(side)
  let start_rank = case side {
    typedefs.White -> 1
    typedefs.Black -> 6
  }
  let advances = case square.offset(from, 0, step) {
    Ok(to) ->
      case !bitboard.contains(occupied, to) {
        False -> []
        True ->
          case
            square.rank(from) == start_rank,
            square.offset(from, 0, 2 * step)
          {
            True, Ok(double) ->
              case bitboard.contains(occupied, double) {
                True -> [to]
                False -> [to, double]
              }
            _, _ -> [to]
          }
      }
    Error(_) -> []
  }
  let captures =
    list.filter_map([-1, 1], fn(file) {
      case square.offset(from, file, step) {
        Ok(to) ->
          case
            bitboard.contains(capturable, to)
            || can_capture_en_passant(position, occupied, to)
          {
            True -> Ok(to)
            False -> Error(Nil)
          }
        Error(_) -> Error(Nil)
      }
    })
  list.append(advances, captures) |> list.flat_map(pawn_destinations(from, _))
}

fn can_capture_en_passant(
  position: Board,
  occupied: Bitboard,
  to: Square,
) -> Bool {
  let side = board.turn(position)
  let enemy_pawns =
    board.pieces(position, typedefs.opposite(side), typedefs.Pawn)
  board.en_passant(position) == Some(to)
  && !bitboard.contains(occupied, to)
  && on_mask(square.offset(to, 0, 0 - board.pawn_step(side)), enemy_pawns)
}

fn pawn_destinations(from: Square, to: Square) -> List(Move) {
  case square.rank(to) {
    0 | 7 ->
      [
        typedefs.PromoteQueen,
        typedefs.PromoteRook,
        typedefs.PromoteBishop,
        typedefs.PromoteKnight,
      ]
      |> list.map(fn(promotion) { typedefs.Move(from, to, Some(promotion)) })
    _ -> [typedefs.normal_move(from, to)]
  }
}

pub fn to_uci(move: Move) -> String {
  let suffix = case move.promotion {
    None -> ""
    Some(typedefs.PromoteQueen) -> "q"
    Some(typedefs.PromoteRook) -> "r"
    Some(typedefs.PromoteBishop) -> "b"
    Some(typedefs.PromoteKnight) -> "n"
  }
  square.to_coordinate(move.from) <> square.to_coordinate(move.to) <> suffix
}

pub fn position_key(position: Board, children: List(Child)) -> board.PositionKey {
  let legal_en_passant = case board.en_passant(position) {
    None -> None
    Some(target) -> {
      let pawns = board.pieces(position, board.turn(position), typedefs.Pawn)
      let capture_exists =
        list.any(children, fn(child) {
          child.move.to == target
          && square.file(child.move.from) != square.file(target)
          && bitboard.contains(pawns, child.move.from)
        })
      case capture_exists {
        True -> Some(target)
        False -> None
      }
    }
  }
  board.position_key(position, legal_en_passant)
}
