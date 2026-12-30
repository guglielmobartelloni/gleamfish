<h1 align="center">♞ Gleamfish</h1>

<p align="center">
  <strong>A UCI chess engine written in Gleam.</strong><br>
  Play from a terminal or a chess GUI, with 64-bit bitboards on Erlang/BEAM.
</p>

<p align="center">
  <a href="https://github.com/guglielmobartelloni/gleamfish/actions/workflows/test.yml"><img alt="Tests" src="https://github.com/guglielmobartelloni/gleamfish/actions/workflows/test.yml/badge.svg"></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#play-in-a-chess-gui">Play in a GUI</a> ·
  <a href="#inside-the-engine">Engine design</a>
</p>

## Quick start

Install Gleam and Erlang/OTP, then run from the repository root. [Gleam installation guide](https://gleam.run/getting-started/installing/)

```sh
gleam run
```

Send UCI commands on stdin, one per line.

```text
uci
isready
position startpos moves e2e4 e7e5
go depth 3
```

The engine reports search progress and returns a `bestmove` line. Send `quit` to exit. It also accepts FEN positions, fixed-depth and node limits, move time and game clocks. Use `go infinite` to search until `stop`.

## Play in a chess GUI

Build an Erlang shipment from the repository root.

```sh
gleam export erlang-shipment
```

Add the executable `bin/gleamfish` as a local UCI engine. The launcher uses Erlang on `PATH` or a local runtime at `build/erlang-runtime`. Rebuild the shipment after source changes. [En Croissant](https://encroissant.org/)

## Inside the engine

- Complete standard legal move generation with 64-bit bitboards and FEN support.
- Iterative deepening and alpha-beta search with incremental evaluation and a bounded transposition cache.

| Perft position | Depth | Legal leaf nodes |
| --- | ---: | ---: |
| Starting position | 5 | 4,865,609 |
| Kiwipete | 4 | 4,085,603 |

These are verified counts from the legal move generator. [Reference perft results](https://chessprogramming.org/Perft_Results)

In a 12-game local match, the optimized engine scored **9/12**, up from **4½/12** for the initial version. Both builds faced Stockfish 19 with its strength limited to `UCI_Elo=1320` at 150 ms per move, using six openings played with both colors. [Initial build](https://github.com/guglielmobartelloni/gleamfish/commit/bb2859673bf112e3cc2dcb9574623860cdfbe6cd) · [Optimized build](https://github.com/guglielmobartelloni/gleamfish/commit/0a08d5c83dadab4a85a480a8c5e79779ad8a6842)

## Development

```sh
gleam test
gleam format --check src test
```

The test suite covers legal move generation, special moves, search, and incremental evaluation. [Browse the tests](test/).
