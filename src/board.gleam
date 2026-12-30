import bitboard.{type Bitboard}
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import square.{type Square}
import typedefs.{type Move, type Piece, type PieceKind, type Side}

type Masks {
  Masks(
    pawn: Bitboard,
    knight: Bitboard,
    bishop: Bitboard,
    rook: Bitboard,
    queen: Bitboard,
    king: Bitboard,
    occupied: Bitboard,
  )
}

/// Occupancy is maintained with the piece masks on each transition.
pub opaque type Board {
  Board(
    white: Masks,
    black: Masks,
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
  Board(
    initial_masks(0),
    initial_masks(56),
    typedefs.White,
    CastlingRights(True, True, True, True),
    None,
    0,
    1,
  )
}

fn initial_masks(back_rank_shift: Int) -> Masks {
  let back_rank = fn(bits) {
    bitboard.shift_left(bitboard.from_int(bits), back_rank_shift)
  }
  let pawns = case back_rank_shift {
    0 -> bitboard.from_int(0x000000000000FF00)
    _ -> bitboard.from_int(0x00FF000000000000)
  }
  Masks(
    pawns,
    back_rank(0x42),
    back_rank(0x24),
    back_rank(0x81),
    back_rank(0x08),
    back_rank(0x10),
    bitboard.union(pawns, back_rank(0xFF)),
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
  let zero = bitboard.empty()
  let empty = Masks(zero, zero, zero, zero, zero, zero, zero)
  let initial =
    Board(empty, empty, turn, rights, en_passant, halfmove, fullmove)
  use board <- result.try(
    list.try_fold(placement, initial, fn(board, placement) {
      let #(square, typedefs.Piece(side, kind)) = placement
      case bitboard.contains(occupancy(board), square) {
        True -> Error(Nil)
        False -> {
          let masks = side_masks(board, side)
          let placed = bitboard.singleton(square)
          let updated =
            set_mask(
              masks,
              kind,
              bitboard.union(piece_mask(masks, kind), placed),
            )
          let updated =
            Masks(..updated, occupied: bitboard.union(masks.occupied, placed))
          case side {
            typedefs.White -> Ok(Board(..board, white: updated))
            typedefs.Black -> Ok(Board(..board, black: updated))
          }
        }
      }
    }),
  )
  case
    halfmove >= 0
    && fullmove >= 1
    && one_king(board, typedefs.White)
    && one_king(board, typedefs.Black)
    && valid_en_passant(board, occupancy(board))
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

fn side_masks(board: Board, side: Side) -> Masks {
  case side {
    typedefs.White -> board.white
    typedefs.Black -> board.black
  }
}

fn piece_mask(masks: Masks, kind: PieceKind) -> Bitboard {
  case kind {
    typedefs.Pawn -> masks.pawn
    typedefs.Knight -> masks.knight
    typedefs.Bishop -> masks.bishop
    typedefs.Rook -> masks.rook
    typedefs.Queen -> masks.queen
    typedefs.King -> masks.king
  }
}

pub fn pieces(board: Board, side: Side, kind: PieceKind) -> Bitboard {
  piece_mask(side_masks(board, side), kind)
}

pub fn attack_piece_masks(
  board: Board,
  side: Side,
) -> #(Bitboard, Bitboard, Bitboard, Bitboard, Bitboard) {
  let masks = side_masks(board, side)
  #(
    masks.pawn,
    masks.knight,
    masks.king,
    bitboard.union(masks.bishop, masks.queen),
    bitboard.union(masks.rook, masks.queen),
  )
}

pub fn has_pawn_or_major_piece(board: Board) -> Bool {
  let empty = bitboard.empty()
  board.white.pawn != empty
  || board.black.pawn != empty
  || board.white.rook != empty
  || board.black.rook != empty
  || board.white.queen != empty
  || board.black.queen != empty
}

pub const kinds = [
  typedefs.Pawn,
  typedefs.Knight,
  typedefs.Bishop,
  typedefs.Rook,
  typedefs.Queen,
  typedefs.King,
]

fn set_mask(masks: Masks, kind: PieceKind, bits: Bitboard) -> Masks {
  case kind {
    typedefs.Pawn -> Masks(..masks, pawn: bits)
    typedefs.Knight -> Masks(..masks, knight: bits)
    typedefs.Bishop -> Masks(..masks, bishop: bits)
    typedefs.Rook -> Masks(..masks, rook: bits)
    typedefs.Queen -> Masks(..masks, queen: bits)
    typedefs.King -> Masks(..masks, king: bits)
  }
}

pub fn get_side_bitboard(board: Board, side: Side) -> Bitboard {
  side_masks(board, side).occupied
}

pub fn occupancy(board: Board) -> Bitboard {
  bitboard.union(board.white.occupied, board.black.occupied)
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
  find_piece(side_masks(board, side), bitboard.singleton(square))
}

fn find_piece(masks: Masks, at: Bitboard) -> Result(PieceKind, Nil) {
  case bitboard.overlaps(masks.occupied, at) {
    False -> Error(Nil)
    True ->
      list.find(kinds, fn(kind) {
        bitboard.overlaps(piece_mask(masks, kind), at)
      })
  }
}

pub fn pawn_step(side: Side) -> Int {
  case side {
    typedefs.White -> 1
    typedefs.Black -> -1
  }
}

fn is_en_passant(board: Board, move: Move, kind: PieceKind) -> Bool {
  kind == typedefs.Pawn
  && board.en_passant == Some(move.to)
  && square.file(move.from) != square.file(move.to)
}

pub fn capture_square(board: Board, move: Move, kind: PieceKind) -> Square {
  case is_en_passant(board, move, kind) {
    True -> {
      let assert Ok(square) =
        square.offset(move.to, 0, 0 - pawn_step(board.turn))
      square
    }
    False -> move.to
  }
}

pub fn castling_wing(move: Move, kind: PieceKind) -> Option(Wing) {
  case kind {
    typedefs.King ->
      case square.to_int(move.to) - square.to_int(move.from) {
        2 -> Some(KingSide)
        -2 -> Some(QueenSide)
        _ -> None
      }
    _ -> None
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
  let capture = capture_square(board, move, kind)
  let capture_mask = case capture == move.to {
    True -> destination
    False -> bitboard.singleton(capture)
  }
  let theirs = side_masks(board, enemy)
  let captured = find_piece(theirs, capture_mask)
  let theirs = case captured {
    Ok(victim) -> {
      let updated =
        set_mask(
          theirs,
          victim,
          bitboard.difference(piece_mask(theirs, victim), capture_mask),
        )
      Masks(
        ..updated,
        occupied: bitboard.difference(theirs.occupied, capture_mask),
      )
    }
    Error(_) -> theirs
  }
  let ours = side_masks(board, side)
  let ours = case move.promotion {
    Some(promotion) -> {
      let promoted = typedefs.promoted_kind(promotion)
      let updated =
        set_mask(
          ours,
          kind,
          bitboard.difference(piece_mask(ours, kind), source),
        )
      let updated =
        set_mask(
          updated,
          promoted,
          bitboard.union(piece_mask(updated, promoted), destination),
        )
      Masks(
        ..updated,
        occupied: relocate_mask(ours.occupied, source, destination),
      )
    }
    None -> relocate_piece(ours, kind, source, destination)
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
  let delta = square.to_int(move.to) - square.to_int(move.from)
  let ours = case castling_wing(move, kind) {
    Some(wing) -> move_castle_rook(ours, side, wing)
    None -> ours
  }
  let en_passant = case kind == typedefs.Pawn && delta == 16 * step {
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
  let #(white, black) = case side {
    typedefs.White -> #(ours, theirs)
    typedefs.Black -> #(theirs, ours)
  }
  Board(white, black, enemy, rights, en_passant, halfmove, fullmove)
}

fn relocate_mask(
  bits: Bitboard,
  source: Bitboard,
  destination: Bitboard,
) -> Bitboard {
  bitboard.union(bitboard.difference(bits, source), destination)
}

fn relocate_piece(
  masks: Masks,
  kind: PieceKind,
  source: Bitboard,
  destination: Bitboard,
) -> Masks {
  let updated =
    set_mask(
      masks,
      kind,
      relocate_mask(piece_mask(masks, kind), source, destination),
    )
  Masks(..updated, occupied: relocate_mask(masks.occupied, source, destination))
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

fn move_castle_rook(masks: Masks, side: Side, wing: Wing) -> Masks {
  let castle = castle(side, wing)
  relocate_piece(
    masks,
    typedefs.Rook,
    bitboard.singleton(castle.rook),
    bitboard.singleton(castle.across),
  )
}

pub opaque type PositionKey {
  PositionKey(Masks, Masks, Side, CastlingRights, Option(Square))
}

pub fn position_key(
  board: Board,
  legal_en_passant: Option(Square),
) -> PositionKey {
  PositionKey(
    board.white,
    board.black,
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
