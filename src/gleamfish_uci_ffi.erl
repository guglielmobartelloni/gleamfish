-module(gleamfish_uci_ffi).
-export([run/2, monotonic_ms/0]).

-record(search, {pid, monitor, best, hold}).

monotonic_ms() ->
    erlang:monotonic_time(millisecond).

run(Initial, Handle) ->
    Parent = self(),
    Reader = spawn(fun() -> read_lines(Parent) end),
    try loop(Initial, Handle, none, false)
    after exit(Reader, kill)
    end.

read_lines(Parent) ->
    case io:get_line("") of
        eof -> Parent ! input_closed;
        {error, _} -> Parent ! input_closed;
        Line ->
            Parent ! {input, unicode:characters_to_binary(Line)},
            read_lines(Parent)
    end.

loop(Session, Handle, Search, Closed) ->
    receive
        {input, Line} ->
            case Handle(Session, Line) of
                {reply, Lines} ->
                    lists:foreach(fun write_line/1, Lines),
                    loop(Session, Handle, Search, Closed);
                {reset, NewSession} ->
                    cancel(Search),
                    loop(NewSession, Handle, none, Closed);
                {start, Fallback, Hold, Work} ->
                    cancel(Search),
                    loop(Session, Handle, launch(Fallback, Hold, Work), Closed);
                stop ->
                    stop(Search),
                    continue(Session, Handle, Closed);
                quit ->
                    cancel(Search),
                    nil
            end;
        input_closed ->
            case Search of
                none -> nil;
                #search{hold = true} -> stop(Search);
                _ -> loop(Session, Handle, Search, true)
            end;
        {progress, Pid, Line, Best} when Search#search.pid =:= Pid ->
            write_line(Line),
            loop(Session, Handle, Search#search{best = Best}, Closed);
        {finished, Pid, Best} when Search#search.pid =:= Pid ->
            erlang:demonitor(Search#search.monitor, [flush]),
            case Search#search.hold of
                true ->
                    loop(Session, Handle, Search#search{pid = none, monitor = none, best = Best}, Closed);
                false ->
                    bestmove(Best),
                    continue(Session, Handle, Closed)
            end;
        {'DOWN', Monitor, process, _, _} when Search#search.monitor =:= Monitor ->
            case Search#search.hold of
                true -> loop(Session, Handle, Search#search{pid = none, monitor = none}, Closed);
                false ->
                    bestmove(Search#search.best),
                    continue(Session, Handle, Closed)
            end;
        _ ->
            loop(Session, Handle, Search, Closed)
    end.

continue(_, _, true) -> nil;
continue(Session, Handle, false) -> loop(Session, Handle, none, false).

launch(Fallback, Hold, Work) ->
    Parent = self(),
    {Pid, Monitor} = spawn_monitor(fun() ->
        Worker = self(),
        Publish = fun(Line, Best) -> Parent ! {progress, Worker, Line, Best}, nil end,
        Parent ! {finished, Worker, Work(Publish)}
    end),
    #search{pid = Pid, monitor = Monitor, best = Fallback, hold = Hold}.

cancel(none) -> nil;
cancel(#search{pid = none}) -> nil;
cancel(#search{pid = Pid, monitor = Monitor}) ->
    erlang:demonitor(Monitor, [flush]),
    exit(Pid, kill),
    nil.

stop(none) -> nil;
stop(Search) ->
    cancel(Search),
    bestmove(Search#search.best),
    nil.

bestmove(Best) -> write_line(["bestmove ", Best]).

write_line(Line) -> io:put_chars([Line, $\n]).
