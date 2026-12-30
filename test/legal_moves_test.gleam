import board.{type Board}
import fen
import gleam/list
import gleeunit/should
import move
import square
import typedefs

fn perft(position: Board, depth: Int) -> Int {
  case depth {
    0 -> 1
    1 -> list.length(move.legal_children(position))
    _ ->
      move.legal_children(position)
      |> list.fold(0, fn(nodes, child) {
        nodes + perft(child.position, depth - 1)
      })
  }
}

fn parse(text: String) -> Board {
  let assert Ok(position) = fen.parse(text)
  position
}

fn play(position: Board, uci: String) -> Board {
  let assert Ok(child) =
    list.find(move.legal_children(position), fn(child) {
      move.to_uci(child.move) == uci
    })
  child.position
}

fn moves(position: Board) -> List(String) {
  move.legal_children(position)
  |> list.map(fn(child) { move.to_uci(child.move) })
}

pub fn start_position_perft_test() {
  let start = board.init()
  perft(start, 1) |> should.equal(20)
  perft(start, 2) |> should.equal(400)
  perft(start, 3) |> should.equal(8902)
  perft(start, 4) |> should.equal(197_281)
}

pub fn kiwipete_perft_test() {
  let position =
    parse(
      "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
    )
  perft(position, 1) |> should.equal(48)
  perft(position, 2) |> should.equal(2039)
  perft(position, 3) |> should.equal(97_862)
}

pub fn en_passant_and_discovered_check_test() {
  let position = parse("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
  let next = play(position, "e5d6")
  let assert Ok(d5) = square.from_coordinate("d5")
  let assert Ok(d6) = square.from_coordinate("d6")
  board.piece_at(next, d5) |> should.equal(Error(Nil))
  board.piece_at(next, d6)
  |> should.equal(Ok(typedefs.Piece(typedefs.White, typedefs.Pawn)))

  parse("k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
  |> moves
  |> list.contains("e5d6")
  |> should.be_false()
}

pub fn castling_and_rook_rights_test() {
  let position = parse("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
  let next = play(position, "e1g1")
  let assert Ok(f1) = square.from_coordinate("f1")
  board.piece_at(next, f1)
  |> should.equal(Ok(typedefs.Piece(typedefs.White, typedefs.Rook)))
  board.can_castle(next, typedefs.White, board.QueenSide) |> should.be_false()
  board.can_castle(next, typedefs.White, board.KingSide) |> should.be_false()

  let capture = play(position, "a1a8")
  board.can_castle(capture, typedefs.White, board.QueenSide)
  |> should.be_false()
  board.can_castle(capture, typedefs.Black, board.QueenSide)
  |> should.be_false()
  board.can_castle(capture, typedefs.Black, board.KingSide) |> should.be_true()

  parse("k4r2/8/8/8/8/8/8/4K2R w K - 0 1")
  |> moves
  |> list.contains("e1g1")
  |> should.be_false()
}

pub fn all_underpromotions_are_available_test() {
  let position = parse("7k/P7/8/8/8/8/8/7K w - - 0 1")
  let available = moves(position)
  list.each(["a7a8q", "a7a8r", "a7a8b", "a7a8n"], fn(uci) {
    list.contains(available, uci) |> should.be_true()
  })
  let next = play(position, "a7a8n")
  let assert Ok(a8) = square.from_coordinate("a8")
  board.piece_at(next, a8)
  |> should.equal(Ok(typedefs.Piece(typedefs.White, typedefs.Knight)))
}
