import board.{type Board}
import fen
import gleam/list
import gleeunit/should
import move
import square
import typedefs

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
  move.perft(start, 1) |> should.equal(20)
  move.perft(start, 2) |> should.equal(400)
  move.perft(start, 3) |> should.equal(8902)
  move.perft(start, 4) |> should.equal(197_281)
}

pub fn kiwipete_perft_test() {
  let position =
    parse(
      "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
    )
  move.perft(position, 1) |> should.equal(48)
  move.perft(position, 2) |> should.equal(2039)
  move.perft(position, 3) |> should.equal(97_862)
}

pub fn pinned_rook_can_only_move_along_the_pin_test() {
  let position = parse("k3r3/8/8/8/8/8/4R3/4K3 w - - 0 1")
  let available = moves(position)
  list.contains(available, "e2f2") |> should.be_false()
  list.contains(available, "e2e8") |> should.be_true()
}

pub fn legal_move_probe_detects_stalemate_test() {
  let position = parse("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
  move.has_legal_move(position) |> should.be_false()
  move.in_check(position, board.turn(position)) |> should.be_false()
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

pub fn bulk_pawn_counts_keep_shared_capture_destinations_test() {
  [
    #("4k3/8/8/3n4/2P1P3/8/8/4K3 w - - 0 1", "c4d5", "e4d5"),
    #("4k3/8/8/8/2pPp3/8/8/4K3 b - d3 0 1", "c4d3", "e4d3"),
  ]
  |> list.each(fn(fixture) {
    let position = parse(fixture.0)
    let available = moves(position)
    list.contains(available, fixture.1) |> should.be_true()
    list.contains(available, fixture.2) |> should.be_true()
    move.perft(position, 1) |> should.equal(list.length(available))
  })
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
  move.perft(position, 1) |> should.equal(list.length(available))
  list.each(["a7a8q", "a7a8r", "a7a8b", "a7a8n"], fn(uci) {
    list.contains(available, uci) |> should.be_true()
  })
  let next = play(position, "a7a8n")
  let assert Ok(a8) = square.from_coordinate("a8")
  board.piece_at(next, a8)
  |> should.equal(Ok(typedefs.Piece(typedefs.White, typedefs.Knight)))
}
