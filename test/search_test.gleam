import board
import evaluation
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

pub fn incremental_evaluation_matches_full_score_on_special_moves_test() {
  [
    "r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1", "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1",
    "1r5k/P7/8/8/8/8/8/7K w - - 0 1",
  ]
  |> list.each(fn(text) {
    let assert Ok(position) = fen.parse(text)
    let score = evaluation.evaluate(position)
    list.each(move.legal_moves(position), fn(prepared) {
      evaluation.after_move(
        position,
        score,
        move.move_of(prepared),
        move.kind_of(prepared),
      )
      |> should.equal(evaluation.evaluate(move.apply_legal(position, prepared)))
    })
  })
}
