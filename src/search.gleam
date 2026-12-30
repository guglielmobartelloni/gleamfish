import bitboard
import board.{type Board, type PositionKey}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import move.{type Child}
import square
import typedefs.{type Move, type PieceKind, type Side}

pub type Limits {
  Limits(depth: Int, nodes: Option(Int), milliseconds: Option(Int))
}

pub type Report {
  Report(best: Move, score: Int, depth: Int, nodes: Int, milliseconds: Int)
}

type Budget {
  Budget(nodes: Option(Int), deadline: Option(Int))
}

const mate = 30_000

const infinity = 32_000

@external(erlang, "gleamfish_uci_ffi", "monotonic_ms")
fn monotonic_ms() -> Int

/// Searches a nonempty selection of legal root moves. Each completed depth
/// publishes a result, so the protocol can stop at any point and use it.
/// History starts with the current position and runs backwards through play.
pub fn run(
  position: Board,
  roots: List(Child),
  history: List(PositionKey),
  limits: Limits,
  publish: fn(Report) -> Nil,
) -> Option(Move) {
  case roots {
    [] -> None
    [first, ..] -> {
      let start = monotonic_ms()
      let budget =
        Budget(
          limits.nodes,
          option.map(limits.milliseconds, fn(ms) { start + ms }),
        )
      Some(iterate(
        position,
        roots,
        history,
        limits.depth,
        budget,
        1,
        0,
        first.move,
        start,
        publish,
      ))
    }
  }
}

fn iterate(
  position: Board,
  roots: List(Child),
  history: List(PositionKey),
  maximum: Int,
  budget: Budget,
  depth: Int,
  nodes: Int,
  best: Move,
  start: Int,
  publish: fn(Report) -> Nil,
) -> Move {
  case depth > maximum {
    True -> best
    False -> {
      let ordered = order_moves(position, roots, Some(best))
      case
        search_root(ordered, depth, history, budget, 0 - infinity, best, nodes)
      {
        Error(_) -> best
        Ok(#(choice, score, nodes)) -> {
          publish(Report(
            choice,
            score,
            depth,
            nodes,
            int.max(0, monotonic_ms() - start),
          ))
          case int.absolute_value(score) >= mate - depth {
            True -> choice
            False ->
              iterate(
                position,
                roots,
                history,
                maximum,
                budget,
                depth + 1,
                nodes,
                choice,
                start,
                publish,
              )
          }
        }
      }
    }
  }
}

fn search_root(
  roots: List(Child),
  depth: Int,
  history: List(PositionKey),
  budget: Budget,
  alpha: Int,
  best: Move,
  nodes: Int,
) -> Result(#(Move, Int, Int), Nil) {
  case roots {
    [] -> Ok(#(best, alpha, nodes))
    [child, ..rest] -> {
      use #(score, nodes) <- result.try(negamax(
        child.position,
        depth - 1,
        1,
        0 - infinity,
        0 - alpha,
        history,
        budget,
        nodes,
      ))
      let score = 0 - score
      case score > alpha {
        True ->
          search_root(rest, depth, history, budget, score, child.move, nodes)
        False -> search_root(rest, depth, history, budget, alpha, best, nodes)
      }
    }
  }
}

fn negamax(
  position: Board,
  depth: Int,
  ply: Int,
  alpha: Int,
  beta: Int,
  history: List(PositionKey),
  budget: Budget,
  nodes: Int,
) -> Result(#(Int, Int), Nil) {
  use nodes <- result.try(visit(budget, nodes))
  let children = move.legal_children(position)
  let side = board.turn(position)
  case children {
    [] ->
      case move.in_check(position, side) {
        True -> Ok(#(ply - mate, nodes))
        False -> Ok(#(0, nodes))
      }
    _ -> {
      let key = move.position_key(position, children)
      case is_draw(position, key, history), depth {
        True, _ -> Ok(#(0, nodes))
        False, 0 -> Ok(#(evaluate(position, side), nodes))
        False, _ ->
          search_children(
            order_moves(position, children, None),
            depth,
            ply,
            alpha,
            beta,
            0 - infinity,
            [key, ..history],
            budget,
            nodes,
          )
      }
    }
  }
}

fn search_children(
  children: List(Child),
  depth: Int,
  ply: Int,
  alpha: Int,
  beta: Int,
  best: Int,
  history: List(PositionKey),
  budget: Budget,
  nodes: Int,
) -> Result(#(Int, Int), Nil) {
  case children {
    [] -> Ok(#(best, nodes))
    [child, ..rest] -> {
      use #(score, nodes) <- result.try(negamax(
        child.position,
        depth - 1,
        ply + 1,
        0 - beta,
        0 - alpha,
        history,
        budget,
        nodes,
      ))
      let score = 0 - score
      case score >= beta {
        True -> Ok(#(score, nodes))
        False ->
          search_children(
            rest,
            depth,
            ply,
            int.max(score, alpha),
            beta,
            int.max(score, best),
            history,
            budget,
            nodes,
          )
      }
    }
  }
}

fn visit(budget: Budget, nodes: Int) -> Result(Int, Nil) {
  let out_of_nodes = case budget.nodes {
    Some(maximum) -> nodes >= maximum
    None -> False
  }
  let out_of_time = case budget.deadline {
    Some(deadline) -> monotonic_ms() >= deadline
    None -> False
  }
  case out_of_nodes || out_of_time {
    True -> Error(Nil)
    False -> Ok(nodes + 1)
  }
}

fn is_draw(
  position: Board,
  key: PositionKey,
  history: List(PositionKey),
) -> Bool {
  let halfmove = board.halfmove(position)
  halfmove >= 100
  || {
    halfmove >= 8
    && list.count(list.take(history, halfmove), fn(prior) { prior == key }) >= 2
  }
  || insufficient_material(position)
}

fn insufficient_material(position: Board) -> Bool {
  let combined = fn(kind) {
    bitboard.union(
      board.pieces(position, typedefs.White, kind),
      board.pieces(position, typedefs.Black, kind),
    )
  }
  let major =
    bitboard.union(
      combined(typedefs.Pawn),
      bitboard.union(combined(typedefs.Rook), combined(typedefs.Queen)),
    )
  case major == bitboard.empty() {
    False -> False
    True -> {
      let bishops = bitboard.squares(combined(typedefs.Bishop))
      let knights = bitboard.squares(combined(typedefs.Knight))
      case bishops, knights {
        [], [] | [], [_] | [_], [] -> True
        [first, ..rest], [] -> {
          let colour = fn(square) {
            { square.file(square) + square.rank(square) } % 2
          }
          list.all(rest, fn(at) { colour(at) == colour(first) })
        }
        _, _ -> False
      }
    }
  }
}

fn order_moves(
  position: Board,
  children: List(Child),
  preferred: Option(Move),
) -> List(Child) {
  let enemy = typedefs.opposite(board.turn(position))
  children
  |> list.map(fn(child) {
    let order = case Some(child.move) == preferred {
      True -> 100_000
      False -> {
        let capture = case board.piece_kind_at(position, enemy, child.move.to) {
          Ok(victim) -> piece_value(victim)
          Error(_) -> 0
        }
        let promotion = case child.move.promotion {
          Some(promotion) -> piece_value(typedefs.promoted_kind(promotion))
          None -> 0
        }
        capture + promotion
      }
    }
    #(order, child)
  })
  |> list.sort(fn(a, b) { int.compare(b.0, a.0) })
  |> list.map(fn(entry) { entry.1 })
}

fn evaluate(position: Board, side: Side) -> Int {
  evaluate_side(position, side)
  - evaluate_side(position, typedefs.opposite(side))
}

fn evaluate_side(position: Board, side: Side) -> Int {
  list.fold(board.kinds, 0, fn(score, kind) {
    board.pieces(position, side, kind)
    |> bitboard.squares
    |> list.fold(score, fn(score, square) {
      score + piece_value(kind) + placement_bonus(kind, square, side)
    })
  })
}

fn placement_bonus(kind: PieceKind, square: square.Square, side: Side) -> Int {
  let file = square.file(square)
  let rank = case side {
    typedefs.White -> square.rank(square)
    typedefs.Black -> 7 - square.rank(square)
  }
  let file_centre = int.min(file, 7 - file)
  let centre = file_centre + int.min(rank, 7 - rank)
  case kind {
    typedefs.Pawn -> 8 * rank + 6 * file_centre
    typedefs.Knight -> 10 * centre
    typedefs.Bishop -> 5 * centre
    typedefs.Rook -> 4 * rank
    typedefs.Queen -> 2 * centre
    typedefs.King -> 0 - 4 * centre
  }
}

fn piece_value(kind: PieceKind) -> Int {
  case kind {
    typedefs.Pawn -> 100
    typedefs.Knight -> 320
    typedefs.Bishop -> 330
    typedefs.Rook -> 500
    typedefs.Queen -> 900
    typedefs.King -> 0
  }
}

pub fn score_uci(score: Int) -> String {
  let magnitude = int.absolute_value(score)
  case magnitude > mate - 128 {
    False -> "cp " <> int.to_string(score)
    True -> {
      let moves = { mate - magnitude + 1 } / 2
      "mate "
      <> int.to_string(case score < 0 {
        True -> 0 - moves
        False -> moves
      })
    }
  }
}
