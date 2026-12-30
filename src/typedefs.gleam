import gleam/option.{type Option, None}
import square.{type Square}

pub type Side {
  White
  Black
}

pub fn opposite(side: Side) -> Side {
  case side {
    White -> Black
    Black -> White
  }
}

pub type PieceKind {
  Pawn
  Knight
  Bishop
  Rook
  Queen
  King
}

pub type Piece {
  Piece(side: Side, kind: PieceKind)
}

pub type Promotion {
  PromoteQueen
  PromoteRook
  PromoteBishop
  PromoteKnight
}

pub fn promoted_kind(promotion: Promotion) -> PieceKind {
  case promotion {
    PromoteQueen -> Queen
    PromoteRook -> Rook
    PromoteBishop -> Bishop
    PromoteKnight -> Knight
  }
}

pub type Move {
  Move(from: Square, to: Square, promotion: Option(Promotion))
}

pub fn normal_move(from: Square, to: Square) -> Move {
  Move(from, to, None)
}
