import bitboard
import board.{type Board, type PositionKey}
import evaluation
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import move.{type Child, type LegalMove}
import square
import typedefs.{type Move}

pub type Limits {
  Limits(depth: Int, nodes: Option(Int), milliseconds: Option(Int))
}

pub type Report {
  Report(best: Move, score: Int, depth: Int, nodes: Int, milliseconds: Int)
}

type SearchCache

type ScoreKey {
  ScoreKey(position: PositionKey, depth: Int, ply: Int, halfmove: Int)
}

type Bound {
  Exact
  AtLeast
  AtMost
}

type CachedScore {
  CachedScore(score: Int, bound: Bound)
}

type Budget {
  Budget(nodes: Option(Int), deadline: Option(Int), cache: SearchCache)
}

@external(erlang, "gleamfish_search_ffi", "with_cache")
fn with_cache(search: fn(SearchCache) -> a) -> a

@external(erlang, "gleamfish_search_ffi", "lookup_hint")
fn lookup_hint(cache: SearchCache, position: PositionKey) -> Option(Move)

@external(erlang, "gleamfish_search_ffi", "remember_hint")
fn remember_hint(cache: SearchCache, position: PositionKey, move: Move) -> Nil

@external(erlang, "gleamfish_search_ffi", "lookup_killer")
fn lookup_killer(cache: SearchCache, ply: Int) -> Option(Move)

@external(erlang, "gleamfish_search_ffi", "remember_killer")
fn remember_killer(cache: SearchCache, ply: Int, move: Move) -> Nil

@external(erlang, "gleamfish_search_ffi", "lookup_score")
fn lookup_score(cache: SearchCache, key: ScoreKey) -> Option(CachedScore)

@external(erlang, "gleamfish_search_ffi", "remember_score")
fn remember_score(cache: SearchCache, key: ScoreKey, score: CachedScore) -> Nil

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
      use cache <- with_cache()
      let start = monotonic_ms()
      let budget =
        Budget(
          limits.nodes,
          option.map(limits.milliseconds, fn(ms) { start + ms }),
          cache,
        )
      Some(iterate(
        position,
        evaluation.evaluate(position),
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
  position_score: Int,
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
      let ordered =
        order_moves(position, roots, fn(child) { child.move }, Some(best), None)
      case
        search_root(
          position,
          position_score,
          ordered,
          depth,
          history,
          budget,
          0 - infinity,
          best,
          nodes,
        )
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
                position_score,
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
  position: Board,
  position_score: Int,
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
      let assert Ok(kind) =
        board.piece_kind_at(position, board.turn(position), child.move.from)
      use #(score, nodes) <- result.try(score_child(
        child.position,
        evaluation.after_move(position, position_score, child.move, kind),
        depth - 1,
        1,
        alpha,
        infinity,
        history,
        budget,
        nodes,
        alpha == 0 - infinity,
      ))
      case score > alpha {
        True ->
          search_root(
            position,
            position_score,
            rest,
            depth,
            history,
            budget,
            score,
            child.move,
            nodes,
          )
        False ->
          search_root(
            position,
            position_score,
            rest,
            depth,
            history,
            budget,
            alpha,
            best,
            nodes,
          )
      }
    }
  }
}

fn negamax(
  position: Board,
  position_score: Int,
  depth: Int,
  ply: Int,
  alpha: Int,
  beta: Int,
  history: List(PositionKey),
  budget: Budget,
  nodes: Int,
) -> Result(#(Int, Int), Nil) {
  use nodes <- result.try(visit(budget, nodes))
  case depth {
    0 -> {
      case move.has_legal_move(position) {
        False -> Ok(#(terminal_score(position, ply), nodes))
        True -> {
          // Repetition can only matter after reversible moves, when en passant
          // has already expired.
          let draw =
            is_draw(
              position,
              fn() { board.position_key(position, None) },
              history,
            )
          case draw {
            True -> Ok(#(0, nodes))
            False -> Ok(#(position_score, nodes))
          }
        }
      }
    }
    _ ->
      search_interior(
        position,
        position_score,
        depth,
        ply,
        alpha,
        beta,
        history,
        budget,
        nodes,
      )
  }
}

fn search_interior(
  position: Board,
  position_score: Int,
  depth: Int,
  ply: Int,
  alpha: Int,
  beta: Int,
  history: List(PositionKey),
  budget: Budget,
  nodes: Int,
) -> Result(#(Int, Int), Nil) {
  let halfmove = board.halfmove(position)
  // An irreversible move makes earlier positions irrelevant. Otherwise reuse
  // bounds only when the search ends before a threefold draw can occur.
  let score_key = case halfmove == 0 || halfmove + depth < 8 {
    True ->
      Some(ScoreKey(
        board.position_key(position, board.en_passant(position)),
        depth,
        ply,
        halfmove,
      ))
    False -> None
  }
  let cached = option.then(score_key, lookup_score(budget.cache, _))
  case cached {
    Some(CachedScore(score, Exact)) -> Ok(#(score, nodes))
    Some(CachedScore(score, AtLeast)) if score >= beta -> Ok(#(score, nodes))
    Some(CachedScore(score, AtMost)) if score <= alpha -> Ok(#(score, nodes))
    _ -> {
      let next = case move.legal_moves(position) {
        [] -> Ok(#(terminal_score(position, ply), nodes))
        children -> {
          let key = move.prepared_position_key(position, children)
          case is_draw(position, fn() { key }, history) {
            True -> Ok(#(0, nodes))
            False ->
              search_children(
                position,
                position_score,
                key,
                order_moves(
                  position,
                  children,
                  move.move_of,
                  lookup_hint(budget.cache, key),
                  lookup_killer(budget.cache, ply),
                ),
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
      use #(score, nodes) <- result.try(next)
      case score_key {
        Some(key) -> {
          let bound = case score {
            score if score >= beta -> AtLeast
            score if score <= alpha -> AtMost
            _ -> Exact
          }
          remember_score(budget.cache, key, CachedScore(score, bound))
        }
        None -> Nil
      }
      Ok(#(score, nodes))
    }
  }
}

fn terminal_score(position: Board, ply: Int) -> Int {
  case move.in_check(position, board.turn(position)) {
    True -> ply - mate
    False -> 0
  }
}

fn search_children(
  position: Board,
  position_score: Int,
  key: PositionKey,
  children: List(LegalMove),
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
      use #(score, nodes) <- result.try(score_child(
        move.apply_legal(position, child),
        evaluation.after_move(
          position,
          position_score,
          move.move_of(child),
          move.kind_of(child),
        ),
        depth - 1,
        ply + 1,
        alpha,
        beta,
        history,
        budget,
        nodes,
        best == 0 - infinity,
      ))
      case score > best {
        True -> remember_hint(budget.cache, key, move.move_of(child))
        False -> Nil
      }
      case score >= beta {
        True -> {
          record_quiet_cutoff(position, child, ply, budget.cache)
          Ok(#(score, nodes))
        }
        False ->
          search_children(
            position,
            position_score,
            key,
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

// Quiet cutoffs at a given ply can also cut off sibling positions.
fn record_quiet_cutoff(
  position: Board,
  child: LegalMove,
  ply: Int,
  cache: SearchCache,
) -> Nil {
  let candidate = move.move_of(child)
  let enemy = typedefs.opposite(board.turn(position))
  let captured_at =
    board.capture_square(position, candidate, move.kind_of(child))
  case
    candidate.promotion == None
    && !bitboard.contains(board.get_side_bitboard(position, enemy), captured_at)
  {
    True -> remember_killer(cache, ply, candidate)
    False -> Nil
  }
}

// After the first move, a narrow window can quickly rule out challengers.
// If the probe improves alpha without reaching beta, get its full score.
fn score_child(
  position: Board,
  position_score: Int,
  depth: Int,
  ply: Int,
  alpha: Int,
  beta: Int,
  history: List(PositionKey),
  budget: Budget,
  nodes: Int,
  first: Bool,
) -> Result(#(Int, Int), Nil) {
  let probe_beta = case first || depth == 0 {
    True -> beta
    False -> alpha + 1
  }
  use #(opponent_score, nodes) <- result.try(negamax(
    position,
    position_score,
    depth,
    ply,
    0 - probe_beta,
    0 - alpha,
    history,
    budget,
    nodes,
  ))
  let score = 0 - opponent_score
  case probe_beta < beta && score > alpha && score < beta {
    False -> Ok(#(score, nodes))
    True ->
      negamax(
        position,
        position_score,
        depth,
        ply,
        0 - beta,
        0 - alpha,
        history,
        budget,
        nodes,
      )
      |> result.map(fn(result) { #(0 - result.0, result.1) })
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
  get_key: fn() -> PositionKey,
  history: List(PositionKey),
) -> Bool {
  let halfmove = board.halfmove(position)
  halfmove >= 100
  || {
    halfmove >= 8
    && {
      let key = get_key()
      list.count(list.take(history, halfmove), fn(prior) { prior == key }) >= 2
    }
  }
  || insufficient_material(position)
}

fn insufficient_material(position: Board) -> Bool {
  case board.has_pawn_or_major_piece(position) {
    True -> False
    False -> {
      let combined = fn(kind) {
        bitboard.union(
          board.pieces(position, typedefs.White, kind),
          board.pieces(position, typedefs.Black, kind),
        )
      }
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
  children: List(a),
  get_move: fn(a) -> Move,
  preferred: Option(Move),
  killer: Option(Move),
) -> List(a) {
  let enemy = typedefs.opposite(board.turn(position))
  children
  |> list.map(fn(child) {
    let candidate = get_move(child)
    let order = case Some(candidate) == preferred {
      True -> 100_000
      False -> {
        let capture = case board.piece_kind_at(position, enemy, candidate.to) {
          Ok(victim) -> evaluation.piece_value(victim)
          Error(_) -> 0
        }
        let promotion = case candidate.promotion {
          Some(promotion) ->
            evaluation.piece_value(typedefs.promoted_kind(promotion))
          None -> 0
        }
        case capture + promotion, Some(candidate) == killer {
          0, True -> 75
          priority, _ -> priority
        }
      }
    }
    #(order, child)
  })
  |> list.sort(fn(a, b) { int.compare(b.0, a.0) })
  |> list.map(fn(entry) { entry.1 })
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
