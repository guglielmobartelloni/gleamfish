-module(gleamfish_search_ffi).
-export([with_cache/1, lookup_hint/2, remember_hint/3, lookup_score/2, remember_score/3,
         lookup_killer/2, remember_killer/3]).

-define(SLOTS, 32768).

with_cache(Search) ->
    Cache = ets:new(search_cache, [set, private]),
    try Search(Cache)
    after ets:delete(Cache)
    end.

lookup_hint(Cache, Position) -> lookup(Cache, hint, Position).
remember_hint(Cache, Position, Move) -> remember(Cache, hint, Position, Move).
lookup_score(Cache, Key) -> lookup(Cache, score, Key).
remember_score(Cache, Key, Score) -> remember(Cache, score, Key, Score).

lookup_killer(Cache, Ply) ->
    case ets:lookup(Cache, {killer, Ply}) of
        [{_, Move}] -> {some, Move};
        [] -> none
    end.

remember_killer(Cache, Ply, Move) ->
    true = ets:insert(Cache, {{killer, Ply}, Move}),
    nil.

lookup(Cache, Tag, Key) ->
    Slot = {Tag, erlang:phash2(Key, ?SLOTS)},
    case ets:lookup(Cache, Slot) of
        [{Slot, Key, Value}] -> {some, Value};
        _ -> none
    end.

remember(Cache, Tag, Key, Value) ->
    Slot = {Tag, erlang:phash2(Key, ?SLOTS)},
    true = ets:insert(Cache, {Slot, Key, Value}),
    nil.
