import board.{type Board, type CastlingRights}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import square.{type Square}
import typedefs.{type Piece, type Side}

pub fn parse(fen: String) -> Result(Board, Nil) {
  case
    string.split(string.trim(fen), " ")
    |> list.filter(fn(field) { field != "" })
  {
    [placement, turn, castling, ep, halfmove, fullmove] -> {
      use pieces <- result.try(parse_placement(placement))
      use side <- result.try(parse_side(turn))
      use rights <- result.try(parse_castling(castling))
      use en_passant <- result.try(parse_en_passant(ep))
      use halfmove <- result.try(int.parse(halfmove))
      use fullmove <- result.try(int.parse(fullmove))
      board.from_placement(pieces, side, rights, en_passant, halfmove, fullmove)
    }
    _ -> Error(Nil)
  }
}

fn parse_placement(field: String) -> Result(List(#(Square, Piece)), Nil) {
  let rows = string.split(field, "/")
  case list.length(rows) == 8 {
    True ->
      list.zip(rows, list.range(7, 0))
      |> list.try_fold([], fn(squares, row) {
        parse_rank(string.to_graphemes(row.0), row.1, 0, squares)
      })
    False -> Error(Nil)
  }
}

fn parse_rank(
  symbols: List(String),
  rank: Int,
  file: Int,
  squares: List(#(Square, Piece)),
) -> Result(List(#(Square, Piece)), Nil) {
  case symbols, file {
    [], 8 -> Ok(squares)
    [symbol, ..remaining], file if file < 8 ->
      case int.parse(symbol) {
        Ok(count) if count >= 1 && count <= 8 ->
          parse_rank(remaining, rank, file + count, squares)
        _ -> {
          use piece <- result.try(parse_piece(symbol))
          use at <- result.try(square.from_int(rank * 8 + file))
          parse_rank(remaining, rank, file + 1, [#(at, piece), ..squares])
        }
      }
    _, _ -> Error(Nil)
  }
}

fn parse_piece(symbol: String) -> Result(Piece, Nil) {
  let lower = string.lowercase(symbol)
  let side = case symbol == lower {
    True -> typedefs.Black
    False -> typedefs.White
  }
  case lower {
    "p" -> Ok(typedefs.Piece(side, typedefs.Pawn))
    "n" -> Ok(typedefs.Piece(side, typedefs.Knight))
    "b" -> Ok(typedefs.Piece(side, typedefs.Bishop))
    "r" -> Ok(typedefs.Piece(side, typedefs.Rook))
    "q" -> Ok(typedefs.Piece(side, typedefs.Queen))
    "k" -> Ok(typedefs.Piece(side, typedefs.King))
    _ -> Error(Nil)
  }
}

fn parse_side(symbol: String) -> Result(Side, Nil) {
  case symbol {
    "w" -> Ok(typedefs.White)
    "b" -> Ok(typedefs.Black)
    _ -> Error(Nil)
  }
}

fn parse_castling(field: String) -> Result(CastlingRights, Nil) {
  case field {
    "-" -> Ok(board.CastlingRights(False, False, False, False))
    _ -> {
      let flags = string.to_graphemes(field)
      case
        list.length(list.unique(flags)) == list.length(flags)
        && list.all(flags, list.contains(["K", "Q", "k", "q"], _))
      {
        True ->
          Ok(board.CastlingRights(
            list.contains(flags, "K"),
            list.contains(flags, "Q"),
            list.contains(flags, "k"),
            list.contains(flags, "q"),
          ))
        False -> Error(Nil)
      }
    }
  }
}

fn parse_en_passant(field: String) -> Result(Option(Square), Nil) {
  case field {
    "-" -> Ok(None)
    _ -> square.from_coordinate(field) |> result.map(Some)
  }
}
