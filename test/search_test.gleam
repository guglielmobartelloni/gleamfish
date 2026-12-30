import board
import fen
import gleam/list
import gleam/option.{None, Some}
import gleeunit/should
import move
import search

pub fn searches_for_mate_in_one_test() {
  let assert Ok(position) = fen.parse("7k/8/5KQ1/8/8/8/8/8 w - - 0 1")
  let children = move.legal_children(position)
  let history = [move.position_key(position, children)]
  let assert Some(best) =
    search.run(position, children, history, search.Limits(1, None, None), fn(_) {
      Nil
    })
  let assert Ok(child) = list.find(children, fn(child) { child.move == best })
  move.legal_children(child.position) |> should.equal([])
  move.in_check(child.position, board.turn(child.position)) |> should.be_true()
}

pub fn returns_a_legal_move_when_the_node_budget_is_exhausted_test() {
  let position = board.init()
  let children = move.legal_children(position)
  let history = [move.position_key(position, children)]
  let assert Some(best) =
    search.run(
      position,
      children,
      history,
      search.Limits(4, Some(0), None),
      fn(_) { Nil },
    )
  list.any(children, fn(child) { child.move == best }) |> should.be_true()
}
