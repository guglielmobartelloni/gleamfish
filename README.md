# Gleamfish

A standard chess engine for Erlang/BEAM, with 64-bit bitboards and a UCI interface.

## Run from a terminal

With Gleam and Erlang/OTP installed, start the engine from the repository root.

```sh
gleam run
```

Send these commands on stdin, one per line.

```text
uci
isready
position startpos moves e2e4 e7e5
go depth 3
```

The engine reports search progress and returns a `bestmove` line. Send `quit` to exit.
It accepts FEN positions, fixed-depth and node limits, move time, and game clocks.
`go infinite` searches until a `stop` command.

## Play in a UCI chess GUI

Build the Erlang shipment from the repository root.

```sh
gleam export erlang-shipment
```

Add the executable `bin/gleamfish` as a UCI engine in the GUI. The launcher uses
Erlang on `PATH` or a local runtime at `build/erlang-runtime`. Rebuild the shipment
after source changes.

## Development

```sh
gleam test
gleam format --check src test
```

The legal move tests check the initial position and Kiwipete against reference
perft counts. Search uses iterative deepening and alpha-beta pruning with a
material and piece-placement evaluation.
