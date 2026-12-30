import bitboard.{type Bitboard}
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import glearray
import square.{type Square}
import typedefs.{type Move, type Piece, type PieceKind, type Side}

/// Piece masks are the source of truth; occupancy is derived from them.
pub opaque type Board {
  Board(
    bitboards: glearray.Array(Bitboard),
    turn: Side,
    rights: CastlingRights,
    en_passant: Option(Square),
    halfmove: Int,
    fullmove: Int,
  )
}

pub type CastlingRights {
  CastlingRights(
    white_short: Bool,
    white_long: Bool,
    black_short: Bool,
    black_long: Bool,
  )
}

pub type Wing {
  KingSide
  QueenSide
}

pub type Castle {
  Castle(
    king: Square,
    across: Square,
    to: Square,
    rook: Square,
    clear: List(Square),
  )
}

pub fn init() -> Board {
  let bitboards =
    [
      0x000000000000FF00, 0x0000000000000042, 0x0000000000000024,
      0x0000000000000081, 0x0000000000000008, 0x0000000000000010,
      0x00FF000000000000, 0x4200000000000000, 0x2400000000000000,
      0x8100000000000000, 0x0800000000000000, 0x1000000000000000,
    ]
    |> list.map(bitboard.from_int)
    |> glearray.from_list
  Board(
    bitboards,
    typedefs.White,
    CastlingRights(True, True, True, True),
    None,
    0,
    1,
  )
}

pub fn turn(board: Board) -> Side {
  board.turn
}

pub fn halfmove(board: Board) -> Int {
  board.halfmove
}

pub fn en_passant(board: Board) -> Option(Square) {
  board.en_passant
}

/// Returns the recorded right. Move generation checks the path and attacks.
pub fn can_castle(board: Board, side: Side, wing: Wing) -> Bool {
  case side, wing {
    typedefs.White, KingSide -> board.rights.white_short
    typedefs.White, QueenSide -> board.rights.white_long
    typedefs.Black, KingSide -> board.rights.black_short
    typedefs.Black, QueenSide -> board.rights.black_long
  }
}

pub fn castle(side: Side, wing: Wing) -> Castle {
  let base = case side {
    typedefs.White -> 0
    typedefs.Black -> 56
  }
  let home = fn(file) {
    let assert Ok(square) = square.from_int(base + file)
    square
  }
  case wing {
    KingSide -> Castle(home(4), home(5), home(6), home(7), [home(5), home(6)])
    QueenSide ->
      Castle(home(4), home(3), home(2), home(0), [home(1), home(2), home(3)])
  }
}

pub fn from_placement(
  placement: List(#(Square, Piece)),
  turn: Side,
  rights: CastlingRights,
  en_passant: Option(Square),
  halfmove: Int,
  fullmove: Int,
) -> Result(Board, Nil) {
  let empty = glearray.from_list(list.repeat(bitboard.empty(), 12))
  let #(bitboards, occupied) =
    list.fold(placement, #(empty, bitboard.empty()), fn(acc, entry) {
      let #(array, occupied) = acc
      let #(square, typedefs.Piece(side, kind)) = entry
      let placed = bitboard.singleton(square)
      #(
        update_mask(array, side, kind, fn(bits) { bitboard.union(bits, placed) }),
        bitboard.union(occupied, placed),
      )
    })
  let board = Board(bitboards, turn, rights, en_passant, halfmove, fullmove)
  case
    halfmove >= 0
    && fullmove >= 1
    && list.length(bitboard.squares(occupied)) == list.length(placement)
    && one_king(board, typedefs.White)
    && one_king(board, typedefs.Black)
    && valid_en_passant(board, occupied)
  {
    True -> Ok(board)
    False -> Error(Nil)
  }
}

fn valid_en_passant(board: Board, occupied: Bitboard) -> Bool {
  case board.en_passant {
    None -> True
    Some(target) -> {
      let step = pawn_step(board.turn)
      let enemy = typedefs.opposite(board.turn)
      let expected_rank = case board.turn {
        typedefs.White -> 5
        typedefs.Black -> 2
      }
      case square.offset(target, 0, 0 - step) {
        Ok(pawn) ->
          square.rank(target) == expected_rank
          && !bitboard.contains(occupied, target)
          && bitboard.contains(pieces(board, enemy, typedefs.Pawn), pawn)
        Error(_) -> False
      }
    }
  }
}

fn one_king(board: Board, side: Side) -> Bool {
  case bitboard.squares(pieces(board, side, typedefs.King)) {
    [_] -> True
    _ -> False
  }
}

fn index(side: Side, kind: PieceKind) -> Int {
  let offset = case side {
    typedefs.White -> 0
    typedefs.Black -> 6
  }
  offset
  + case kind {
    typedefs.Pawn -> 0
    typedefs.Knight -> 1
    typedefs.Bishop -> 2
    typedefs.Rook -> 3
    typedefs.Queen -> 4
    typedefs.King -> 5
  }
}

pub fn pieces(board: Board, side: Side, kind: PieceKind) -> Bitboard {
  glearray.get(board.bitboards, index(side, kind))
  |> result.unwrap(bitboard.empty())
}

pub const kinds = [
  typedefs.Pawn,
  typedefs.Knight,
  typedefs.Bishop,
  typedefs.Rook,
  typedefs.Queen,
  typedefs.King,
]

fn update_mask(
  bitboards: glearray.Array(Bitboard),
  side: Side,
  kind: PieceKind,
  update: fn(Bitboard) -> Bitboard,
) -> glearray.Array(Bitboard) {
  let i = index(side, kind)
  let assert Ok(bits) = glearray.get(bitboards, i)
  let assert Ok(updated) = glearray.copy_set(bitboards, i, update(bits))
  updated
}

pub fn get_side_bitboard(board: Board, side: Side) -> Bitboard {
  list.fold(kinds, bitboard.empty(), fn(acc, kind) {
    bitboard.union(acc, pieces(board, side, kind))
  })
}

pub fn occupancy(board: Board) -> Bitboard {
  bitboard.union(
    get_side_bitboard(board, typedefs.White),
    get_side_bitboard(board, typedefs.Black),
  )
}

pub fn piece_at(board: Board, square: Square) -> Result(Piece, Nil) {
  list.find_map([typedefs.White, typedefs.Black], fn(side) {
    piece_kind_at(board, side, square) |> result.map(typedefs.Piece(side, _))
  })
}

pub fn piece_kind_at(
  board: Board,
  side: Side,
  square: Square,
) -> Result(PieceKind, Nil) {
  list.find(kinds, fn(kind) {
    bitboard.contains(pieces(board, side, kind), square)
  })
}

pub fn pawn_step(side: Side) -> Int {
  case side {
    typedefs.White -> 1
    typedefs.Black -> -1
  }
}

/// Applies a pseudo-legal move to a new position. The caller supplies the moving
/// piece kind and is responsible for checking king safety.
pub fn play_unchecked(board: Board, move: Move, kind: PieceKind) -> Board {
  let side = board.turn
  let enemy = typedefs.opposite(side)
  let step = pawn_step(side)
  let destination = bitboard.singleton(move.to)
  let source = bitboard.singleton(move.from)
  let capture = case
    kind == typedefs.Pawn
    && board.en_passant == Some(move.to)
    && square.file(move.from) != square.file(move.to)
  {
    True -> {
      let assert Ok(square) = square.offset(move.to, 0, 0 - step)
      square
    }
    False -> move.to
  }
  let captured = piece_kind_at(board, enemy, capture)
  let bitboards = case captured {
    Ok(victim) ->
      update_mask(board.bitboards, enemy, victim, fn(bits) {
        bitboard.difference(bits, bitboard.singleton(capture))
      })
    Error(_) -> board.bitboards
  }
  let bitboards = case move.promotion {
    Some(promotion) -> {
      let bitboards =
        update_mask(bitboards, side, kind, bitboard.difference(_, source))
      update_mask(
        bitboards,
        side,
        typedefs.promoted_kind(promotion),
        bitboard.union(_, destination),
      )
    }
    None ->
      update_mask(bitboards, side, kind, fn(bits) {
        bitboard.union(bitboard.difference(bits, source), destination)
      })
  }
  let rights = case kind {
    typedefs.King -> clear_king_rights(board.rights, side)
    typedefs.Rook -> clear_rook_right(board.rights, side, move.from)
    _ -> board.rights
  }
  let rights = case captured {
    Ok(typedefs.Rook) -> clear_rook_right(rights, enemy, capture)
    _ -> rights
  }
  let bitboards = case kind, square.file(move.to) - square.file(move.from) {
    typedefs.King, 2 -> move_castle_rook(bitboards, side, KingSide)
    typedefs.King, -2 -> move_castle_rook(bitboards, side, QueenSide)
    _, _ -> bitboards
  }
  let en_passant = case
    kind == typedefs.Pawn
    && square.rank(move.to) - square.rank(move.from) == 2 * step
  {
    True -> option.from_result(square.offset(move.from, 0, step))
    False -> None
  }
  let halfmove = case kind, captured {
    typedefs.Pawn, _ | _, Ok(_) -> 0
    _, Error(_) -> board.halfmove + 1
  }
  let fullmove = case side {
    typedefs.White -> board.fullmove
    typedefs.Black -> board.fullmove + 1
  }
  Board(bitboards, enemy, rights, en_passant, halfmove, fullmove)
}

fn clear_king_rights(rights: CastlingRights, side: Side) -> CastlingRights {
  case side {
    typedefs.White ->
      CastlingRights(..rights, white_short: False, white_long: False)
    typedefs.Black ->
      CastlingRights(..rights, black_short: False, black_long: False)
  }
}

fn clear_rook_right(
  rights: CastlingRights,
  side: Side,
  at: Square,
) -> CastlingRights {
  case side, square.to_int(at) {
    typedefs.White, 7 -> CastlingRights(..rights, white_short: False)
    typedefs.White, 0 -> CastlingRights(..rights, white_long: False)
    typedefs.Black, 63 -> CastlingRights(..rights, black_short: False)
    typedefs.Black, 56 -> CastlingRights(..rights, black_long: False)
    _, _ -> rights
  }
}

fn move_castle_rook(
  bitboards: glearray.Array(Bitboard),
  side: Side,
  wing: Wing,
) -> glearray.Array(Bitboard) {
  let castle = castle(side, wing)
  update_mask(bitboards, side, typedefs.Rook, fn(bits) {
    bitboard.union(
      bitboard.difference(bits, bitboard.singleton(castle.rook)),
      bitboard.singleton(castle.across),
    )
  })
}

pub type PositionKey {
  PositionKey(List(Bitboard), Side, CastlingRights, Option(Square))
}

pub fn position_key(
  board: Board,
  legal_en_passant: Option(Square),
) -> PositionKey {
  PositionKey(
    glearray.to_list(board.bitboards),
    board.turn,
    board.rights,
    legal_en_passant,
  )
}

pub fn is_occupied(bits: Bitboard, square: Square) -> Bool {
  bitboard.contains(bits, square)
}

pub fn print_game(board: Board) -> Bitboard {
  pretty_print(occupancy(board))
}

/// Prints bits from most to least significant, eight per line.
pub fn pretty_print(bits: Bitboard) -> Bitboard {
  list.range(7, 0)
  |> list.each(fn(rank) {
    list.range(7, 0)
    |> list.map(fn(file) {
      let assert Ok(square) = square.from_int(rank * 8 + file)
      case bitboard.contains(bits, square) {
        True -> "1"
        False -> "0"
      }
    })
    |> string.join(" ")
    |> io.println
  })
  io.println("")
  bits
}
