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
  let #(knights, _, _, _) = attack_masks(position)
  knights
}

// Knight and king destinations, then white and black pawn origins.
@external(erlang, "gleamfish_bits_ffi", "attack_masks")
fn attack_masks(square: Square) -> #(Bitboard, Bitboard, Bitboard, Bitboard)

type Ray =
  #(Bitboard, List(Square))

@external(erlang, "gleamfish_bits_ffi", "slider_rays")
fn slider_rays(square: Square) -> #(List(Ray), List(Ray))

@external(erlang, "gleamfish_bits_ffi", "slider_attacks")
fn slider_attacks(
  square: Square,
  occupied: Bitboard,
  diagonal: Bitboard,
  orthogonal: Bitboard,
) -> Bool

@external(erlang, "gleamfish_bits_ffi", "slider_targets")
fn slider_targets(from: Square, occupied: Bitboard, kind: PieceKind) -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "pawn_targets")
fn pawn_targets_for(
  side: Side,
  pawns: Bitboard,
  occupied: Bitboard,
  capturable: Bitboard,
) -> Bitboard

@external(erlang, "gleamfish_bits_ffi", "count_pawn_targets")
fn count_pawn_targets(
  side: Side,
  pawns: Bitboard,
  occupied: Bitboard,
  capturable: Bitboard,
) -> Int

@external(erlang, "gleamfish_bits_ffi", "first_occupied")
fn first_occupied(
  squares: List(Square),
  occupied: Bitboard,
) -> Result(#(Square, List(Square)), Nil)

pub type Child {
  Child(move: Move, position: Board)
}

type Generation {
  Generation(
    position: Board,
    occupied: Bitboard,
    capturable: Bitboard,
    excluded: Bitboard,
    en_passant: Bitboard,
  )
}

fn generation(position: Board) -> Generation {
  let side = board.turn(position)
  let enemy = typedefs.opposite(side)
  let friendly = board.get_side_bitboard(position, side)
  let opponents = board.get_side_bitboard(position, enemy)
  let occupied = bitboard.union(friendly, opponents)
  let enemy_king = board.pieces(position, enemy, typedefs.King)
  let excluded = bitboard.union(friendly, enemy_king)
  let capturable = bitboard.difference(opponents, enemy_king)
  let en_passant = case board.en_passant(position) {
    Some(target) -> bitboard.singleton(target)
    None -> bitboard.empty()
  }
  Generation(position, occupied, capturable, excluded, en_passant)
}

fn pseudo_targets(
  generation: Generation,
  kind: PieceKind,
  from: Square,
) -> Bitboard {
  let targets = case kind {
    typedefs.Pawn -> pawn_targets(generation, from)
    typedefs.Knight -> generate_knight_move(from)
    typedefs.King -> {
      let #(_, steps, _, _) = attack_masks(from)
      bitboard.union(
        steps,
        castle_targets(generation.position, from, generation.occupied),
      )
    }
    _ -> slider_targets(from, generation.occupied, kind)
  }
  bitboard.difference(targets, generation.excluded)
}

type KingSafety {
  KingSafety(king: Square, checked: Bool, pinned: Bitboard)
}

fn king_safety(generation: Generation) -> KingSafety {
  let position = generation.position
  let side = board.turn(position)
  let assert Ok(king) =
    bitboard.first(board.pieces(position, side, typedefs.King))
  let checked =
    attacked(position, king, typedefs.opposite(side), generation.occupied)
  let pinned = case checked {
    True -> bitboard.empty()
    False -> pinned_pieces(position, king, generation.occupied)
  }
  KingSafety(king, checked, pinned)
}

fn legal_targets(
  generation: Generation,
  safety: KingSafety,
  kind: PieceKind,
  from: Square,
) -> Bitboard {
  let targets = pseudo_targets(generation, kind, from)
  let verify =
    safety.checked
    || kind == typedefs.King
    || bitboard.contains(safety.pinned, from)
  case verify, kind {
    True, _ -> safe_targets(generation, safety.king, kind, from, targets)
    False, typedefs.Pawn -> {
      // En passant opens both the source and the victim's square.
      let ep = bitboard.intersection(targets, generation.en_passant)
      let ordinary = bitboard.difference(targets, ep)
      bitboard.union(
        ordinary,
        safe_targets(generation, safety.king, kind, from, ep),
      )
    }
    // A non-king move can only uncover an attack through its origin: even on
    // an ordinary capture, the destination stays occupied.
    False, _ -> targets
  }
}

fn safe_targets(
  generation: Generation,
  king: Square,
  kind: PieceKind,
  from: Square,
  targets: Bitboard,
) -> Bitboard {
  bitboard.fold_squares(targets, bitboard.empty(), fn(legal, to) {
    case safe_after(generation, king, typedefs.normal_move(from, to), kind) {
      True -> bitboard.union(legal, bitboard.singleton(to))
      False -> legal
    }
  })
}

pub opaque type LegalMove {
  LegalMove(move: Move, kind: PieceKind)
}

pub fn move_of(prepared: LegalMove) -> Move {
  prepared.move
}

pub fn kind_of(prepared: LegalMove) -> PieceKind {
  prepared.kind
}

pub fn apply_legal(position: Board, prepared: LegalMove) -> Board {
  board.play_unchecked(position, prepared.move, prepared.kind)
}

pub fn legal_children(position: Board) -> List(Child) {
  list.map(legal_moves(position), fn(prepared) {
    Child(prepared.move, apply_legal(position, prepared))
  })
}

pub fn legal_moves(position: Board) -> List(LegalMove) {
  let generation = generation(position)
  let side = board.turn(position)
  let safety = king_safety(generation)
  list.fold(board.kinds, [], fn(moves, kind) {
    bitboard.fold_squares(
      board.pieces(position, side, kind),
      moves,
      fn(moves, from) {
        bitboard.fold_squares(
          legal_targets(generation, safety, kind, from),
          moves,
          fn(moves, to) { prepend_moves(moves, from, to, kind) },
        )
      },
    )
  })
  |> list.reverse
}

fn prepend_moves(
  moves: List(LegalMove),
  from: Square,
  to: Square,
  kind: PieceKind,
) -> List(LegalMove) {
  case
    kind == typedefs.Pawn && { square.rank(to) == 0 || square.rank(to) == 7 }
  {
    True -> [
      LegalMove(typedefs.Move(from, to, Some(typedefs.PromoteKnight)), kind),
      LegalMove(typedefs.Move(from, to, Some(typedefs.PromoteBishop)), kind),
      LegalMove(typedefs.Move(from, to, Some(typedefs.PromoteRook)), kind),
      LegalMove(typedefs.Move(from, to, Some(typedefs.PromoteQueen)), kind),
      ..moves
    ]
    False -> [LegalMove(typedefs.normal_move(from, to), kind), ..moves]
  }
}

/// Stops at the first legal move, so leaf evaluation need not build the tree.
pub fn has_legal_move(position: Board) -> Bool {
  let generation = generation(position)
  let side = board.turn(position)
  let assert Ok(king) =
    bitboard.first(board.pieces(position, side, typedefs.King))
  list.any(board.kinds, fn(kind) {
    bitboard.any_square(board.pieces(position, side, kind), fn(from) {
      bitboard.any_square(pseudo_targets(generation, kind, from), fn(to) {
        safe_after(generation, king, typedefs.normal_move(from, to), kind)
      })
    })
  })
}

pub fn perft(position: Board, depth: Int) -> Int {
  case depth {
    depth if depth <= 0 -> 1
    1 -> count_legal_moves(position)
    _ ->
      list.fold(legal_moves(position), 0, fn(nodes, prepared) {
        nodes + perft(apply_legal(position, prepared), depth - 1)
      })
  }
}

fn count_legal_moves(position: Board) -> Int {
  let generation = generation(position)
  let safety = king_safety(generation)
  let side = board.turn(position)
  let pawns = count_pawns(generation, safety, side)
  list.fold(
    [
      typedefs.Knight,
      typedefs.Bishop,
      typedefs.Rook,
      typedefs.Queen,
      typedefs.King,
    ],
    pawns,
    fn(total, kind) {
      bitboard.fold_squares(
        board.pieces(position, side, kind),
        total,
        fn(total, from) {
          total + bitboard.count(legal_targets(generation, safety, kind, from))
        },
      )
    },
  )
}

fn count_pawns(generation: Generation, safety: KingSafety, side: Side) -> Int {
  let pawns = board.pieces(generation.position, side, typedefs.Pawn)
  case safety.checked {
    True -> count_each_pawn(generation, safety, side, pawns)
    False -> {
      let pinned = bitboard.intersection(pawns, safety.pinned)
      let unpinned = bitboard.difference(pawns, pinned)
      // Only en passant can uncover a line when moving an unpinned pawn.
      count_pawn_targets(
        side,
        unpinned,
        generation.occupied,
        generation.capturable,
      )
      + count_each_pawn(generation, safety, side, pinned)
      + count_unpinned_en_passant(generation, safety.king, side, unpinned)
    }
  }
}

fn count_each_pawn(
  generation: Generation,
  safety: KingSafety,
  side: Side,
  sources: Bitboard,
) -> Int {
  let promotion_rank = case side {
    typedefs.White -> bitboard.from_int(0xFF00000000000000)
    typedefs.Black -> bitboard.from_int(0xFF)
  }
  bitboard.fold_squares(sources, 0, fn(total, from) {
    let targets = legal_targets(generation, safety, typedefs.Pawn, from)
    total
    + bitboard.count(targets)
    + 3
    * bitboard.count(bitboard.intersection(targets, promotion_rank))
  })
}

fn count_unpinned_en_passant(
  generation: Generation,
  king: Square,
  side: Side,
  pawns: Bitboard,
) -> Int {
  case board.en_passant(generation.position) {
    None -> 0
    Some(target) -> {
      let #(_, _, white_origins, black_origins) = attack_masks(target)
      let origins = case side {
        typedefs.White -> white_origins
        typedefs.Black -> black_origins
      }
      bitboard.fold_squares(
        bitboard.intersection(origins, pawns),
        0,
        fn(total, from) {
          case
            safe_after(
              generation,
              king,
              typedefs.normal_move(from, target),
              typedefs.Pawn,
            )
          {
            True -> total + 1
            False -> total
          }
        },
      )
    }
  }
}

fn pinned_pieces(position: Board, king: Square, occupied: Bitboard) -> Bitboard {
  let side = board.turn(position)
  let enemy = typedefs.opposite(side)
  let friendly = board.get_side_bitboard(position, side)
  let queens = board.pieces(position, enemy, typedefs.Queen)
  let bishops =
    bitboard.union(queens, board.pieces(position, enemy, typedefs.Bishop))
  let rooks =
    bitboard.union(queens, board.pieces(position, enemy, typedefs.Rook))
  let #(diagonals, orthogonals) = slider_rays(king)
  bitboard.union(
    pins_along(diagonals, occupied, friendly, bishops),
    pins_along(orthogonals, occupied, friendly, rooks),
  )
}

fn pins_along(
  rays: List(Ray),
  occupied: Bitboard,
  friendly: Bitboard,
  sliders: Bitboard,
) -> Bitboard {
  case sliders == bitboard.empty() {
    True -> bitboard.empty()
    False ->
      list.fold(rays, bitboard.empty(), fn(pinned, ray) {
        case bitboard.overlaps(ray.0, sliders) {
          False -> pinned
          True ->
            case first_occupied(ray.1, occupied) {
              Ok(#(blocker, rest)) ->
                case
                  bitboard.contains(friendly, blocker)
                  && first_hits(rest, occupied, sliders)
                {
                  True -> bitboard.union(pinned, bitboard.singleton(blocker))
                  False -> pinned
                }
              Error(_) -> pinned
            }
        }
      })
  }
}

pub fn in_check(position: Board, side: Side) -> Bool {
  let assert Ok(king) =
    bitboard.first(board.pieces(position, side, typedefs.King))
  attacked(position, king, typedefs.opposite(side), board.occupancy(position))
}

fn safe_after(
  generation: Generation,
  king: Square,
  candidate: Move,
  kind: PieceKind,
) -> Bool {
  let position = generation.position
  let side = board.turn(position)
  let from = bitboard.singleton(candidate.from)
  let destination = bitboard.singleton(candidate.to)
  let victim =
    bitboard.singleton(board.capture_square(position, candidate, kind))
  let captured = bitboard.intersection(victim, generation.capturable)
  let occupied =
    bitboard.difference(generation.occupied, bitboard.union(from, captured))
  let occupied = bitboard.union(occupied, destination)
  let occupied = case board.castling_wing(candidate, kind) {
    None -> occupied
    Some(wing) -> {
      let castle = board.castle(side, wing)
      bitboard.difference(occupied, bitboard.singleton(castle.rook))
      |> bitboard.union(bitboard.singleton(castle.across))
    }
  }
  let target = case kind {
    typedefs.King -> candidate.to
    _ -> king
  }
  !attacked_after(position, target, typedefs.opposite(side), occupied, captured)
}

fn attacked(
  position: Board,
  target: Square,
  by: Side,
  occupied: Bitboard,
) -> Bool {
  attacked_after(position, target, by, occupied, bitboard.empty())
}

fn attacked_after(
  position: Board,
  target: Square,
  by: Side,
  occupied: Bitboard,
  captured: Bitboard,
) -> Bool {
  let #(knight_targets, king_targets, white_origins, black_origins) =
    attack_masks(target)
  let pawn_origins = case by {
    typedefs.White -> white_origins
    typedefs.Black -> black_origins
  }
  let #(pawns, knights, king, diagonals, orthogonals) =
    board.attack_piece_masks(position, by)
  bitboard.overlaps(pawn_origins, bitboard.difference(pawns, captured))
  || bitboard.overlaps(knight_targets, bitboard.difference(knights, captured))
  || bitboard.overlaps(king_targets, king)
  || slider_attacks(
    target,
    occupied,
    bitboard.difference(diagonals, captured),
    bitboard.difference(orthogonals, captured),
  )
}

fn first_hits(
  squares: List(Square),
  occupied: Bitboard,
  attacks: Bitboard,
) -> Bool {
  case first_occupied(squares, occupied) {
    Ok(#(square, _)) -> bitboard.contains(attacks, square)
    Error(_) -> False
  }
}

fn castle_targets(position: Board, from: Square, occupied: Bitboard) -> Bitboard {
  let side = board.turn(position)
  let enemy = typedefs.opposite(side)
  let rooks = board.pieces(position, side, typedefs.Rook)
  list.fold(
    [board.KingSide, board.QueenSide],
    bitboard.empty(),
    fn(targets, wing) {
      case board.can_castle(position, side, wing) {
        False -> targets
        True -> {
          let castle = board.castle(side, wing)
          let valid =
            from == castle.king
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
            True -> bitboard.union(targets, bitboard.singleton(castle.to))
            False -> targets
          }
        }
      }
    },
  )
}

fn pawn_targets(generation: Generation, from: Square) -> Bitboard {
  pawn_targets_for(
    board.turn(generation.position),
    bitboard.singleton(from),
    generation.occupied,
    bitboard.union(generation.capturable, generation.en_passant),
  )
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
  key_for(position, children, fn(child) { child.move })
}

pub fn prepared_position_key(
  position: Board,
  moves: List(LegalMove),
) -> board.PositionKey {
  key_for(position, moves, move_of)
}

fn key_for(
  position: Board,
  moves: List(a),
  get_move: fn(a) -> Move,
) -> board.PositionKey {
  let legal_en_passant = case board.en_passant(position) {
    None -> None
    Some(target) -> {
      let pawns = board.pieces(position, board.turn(position), typedefs.Pawn)
      let capture_exists =
        list.any(moves, fn(entry) {
          let candidate = get_move(entry)
          candidate.to == target
          && square.file(candidate.from) != square.file(target)
          && bitboard.contains(pawns, candidate.from)
        })
      case capture_exists {
        True -> Some(target)
        False -> None
      }
    }
  }
  board.position_key(position, legal_en_passant)
}
