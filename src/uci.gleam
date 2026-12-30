import board.{type Board, type PositionKey}
import fen
import gleam/dict.{type Dict}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import move.{type Child}
import search
import typedefs

type Session {
  Session(position: Board, history: List(PositionKey))
}

// The Erlang loop owns stdin and search processes. Command parsing and
// position state stay here so they can be handled without a live GUI.
type Action {
  Reply(List(String))
  Reset(Session)
  Start(
    fallback: String,
    hold: Bool,
    work: fn(fn(String, String) -> Nil) -> String,
  )
  Stop
  Quit
}

@external(erlang, "gleamfish_uci_ffi", "run")
fn run(initial: Session, handle: fn(Session, String) -> Action) -> Nil

pub fn main() {
  run(initial(), handle)
}

fn initial() -> Session {
  Session(board.init(), [])
}

fn handle(session: Session, line: String) -> Action {
  let words =
    line
    |> string.trim
    |> string.replace("\t", " ")
    |> string.split(" ")
    |> list.filter(fn(word) { word != "" })
  handle_words(session, words)
}

fn handle_words(session: Session, words: List(String)) -> Action {
  case words {
    ["uci", ..] ->
      Reply(["id name Gleamfish", "id author Gleamfish contributors", "uciok"])
    ["isready", ..] -> Reply(["readyok"])
    ["ucinewgame", ..] -> Reset(initial())
    ["position", ..args] ->
      case read_position(args) {
        Ok(position) -> Reset(position)
        Error(_) -> Reply(["info string Invalid position or move list"])
      }
    ["go", ..args] -> go(session, args)
    ["stop", ..] -> Stop
    ["quit", ..] -> Quit
    ["debug", ..] | ["setoption", ..] | ["ponderhit", ..] | [] -> Reply([])
    [_, ..rest] -> handle_words(session, rest)
  }
}

fn read_position(args: List(String)) -> Result(Session, Nil) {
  case args {
    ["startpos", ..remaining] -> replay(initial(), remaining)
    ["fen", ..fields] ->
      case list.split(fields, 6) {
        #([layout, side, rights, ep, halfmove, fullmove], rest) -> {
          use position <- result.try(
            fen.parse(string.join(
              [layout, side, rights, ep, halfmove, fullmove],
              " ",
            )),
          )
          replay(Session(position, []), rest)
        }
        _ -> Error(Nil)
      }
    _ -> Error(Nil)
  }
}

fn replay(session: Session, args: List(String)) -> Result(Session, Nil) {
  case args {
    [] -> Ok(session)
    ["moves", ..moves] ->
      list.try_fold(moves, session, fn(session, notation) {
        let children = move.legal_children(session.position)
        use child <- result.try(
          list.find(children, fn(child) { move.to_uci(child.move) == notation }),
        )
        let key = move.position_key(session.position, children)
        Ok(Session(child.position, [key, ..session.history]))
      })
    _ -> Error(Nil)
  }
}

type Go {
  Go(numbers: Dict(String, Int), searchmoves: Option(List(String)), hold: Bool)
}

const numeric_parameters = [
  "depth", "nodes", "mate", "movetime", "wtime", "btime", "winc", "binc",
  "movestogo",
]

fn parse_go(args: List(String), options: Go) -> Go {
  case args {
    [] -> options
    ["infinite", ..rest] -> parse_go(rest, Go(..options, hold: True))
    ["searchmoves", ..rest] -> {
      let #(moves, rest) =
        list.split_while(rest, fn(word) {
          word != "infinite" && !list.contains(numeric_parameters, word)
        })
      parse_go(rest, Go(..options, searchmoves: Some(moves)))
    }
    [name, value, ..rest] -> {
      case list.contains(numeric_parameters, name), int.parse(value) {
        True, Ok(value) if value >= 0 ->
          parse_go(
            rest,
            Go(..options, numbers: dict.insert(options.numbers, name, value)),
          )
        _, _ -> parse_go([value, ..rest], options)
      }
    }
    [_] -> options
  }
}

fn go(session: Session, args: List(String)) -> Action {
  let options = parse_go(args, Go(dict.new(), None, False))
  let children = move.legal_children(session.position)
  let key = move.position_key(session.position, children)
  let roots = case options.searchmoves {
    None -> children
    Some(moves) ->
      list.filter(children, fn(child) {
        list.contains(moves, move.to_uci(child.move))
      })
  }
  case roots {
    [] -> Start("0000", options.hold, fn(_) { "0000" })
    [first, ..] -> {
      let limits = search_limits(session.position, options)
      Start(move.to_uci(first.move), options.hold, fn(publish) {
        run_search(session, roots, key, limits, publish)
      })
    }
  }
}

fn search_limits(position: Board, options: Go) -> search.Limits {
  let numbers = options.numbers
  let nodes = option.from_result(dict.get(numbers, "nodes"))
  let millis = case options.hold, dict.get(numbers, "movetime") {
    True, _ -> None
    False, Ok(explicit) -> Some(int.max(1, explicit))
    False, Error(_) -> clock_budget(position, numbers)
  }
  let default_depth = case options.hold || millis != None || nodes != None {
    True -> 64
    False -> 4
  }
  let depth = case dict.get(numbers, "depth"), dict.get(numbers, "mate") {
    Ok(depth), Ok(mate) -> int.min(depth, 2 * mate - 1)
    Ok(depth), Error(_) -> depth
    Error(_), Ok(mate) -> 2 * mate - 1
    Error(_), Error(_) -> default_depth
  }
  search.Limits(int.clamp(depth, 1, 64), nodes, millis)
}

fn clock_budget(position: Board, numbers: Dict(String, Int)) -> Option(Int) {
  let #(time, increment) = case board.turn(position) {
    typedefs.White -> #("wtime", "winc")
    typedefs.Black -> #("btime", "binc")
  }
  case dict.get(numbers, time) {
    Error(_) -> None
    Ok(remaining) -> {
      let increment = result.unwrap(dict.get(numbers, increment), 0)
      let moves = int.max(1, result.unwrap(dict.get(numbers, "movestogo"), 30))
      let reserve = int.min(50, remaining / 10)
      Some(int.max(
        1,
        int.min(remaining - reserve, remaining / moves + 3 * increment / 4),
      ))
    }
  }
}

fn run_search(
  session: Session,
  roots: List(Child),
  key: PositionKey,
  limits: search.Limits,
  publish: fn(String, String) -> Nil,
) -> String {
  let best =
    search.run(
      session.position,
      roots,
      [key, ..session.history],
      limits,
      fn(report) {
        let best = move.to_uci(report.best)
        let info =
          string.join(
            [
              "info depth",
              int.to_string(report.depth),
              "score",
              search.score_uci(report.score),
              "nodes",
              int.to_string(report.nodes),
              "time",
              int.to_string(report.milliseconds),
              "pv",
              best,
            ],
            " ",
          )
        publish(info, best)
      },
    )
  case best {
    Some(best) -> move.to_uci(best)
    None -> "0000"
  }
}
