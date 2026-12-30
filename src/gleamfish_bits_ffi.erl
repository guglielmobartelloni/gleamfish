-module(gleamfish_bits_ffi).
-on_load(init/0).
-export([identity/1, empty/0, low_bits/1, square_mask/1, contains/2,
         overlaps/2, difference/2, shift_left/2, shift_right/2,
         square/1, offset/3, file/1, rank/1, attack_masks/1, slider_rays/1,
         first_occupied/2, slider_targets/3, slider_attacks/4, count/1, first/1, squares/1,
         fold_squares/3, any_square/2, pawn_targets/4, count_pawn_targets/4]).

-define(MASK_64, 16#FFFFFFFFFFFFFFFF).
-define(NOT_FILE_A, 16#FEFEFEFEFEFEFEFE).
-define(NOT_FILE_H, 16#7F7F7F7F7F7F7F7F).

%% Multiplying an isolated bit by this sequence gives a distinct six-bit
%% index for each of the 64 powers of two.
-define(LOW_BIT_SEQUENCE, 16#03F79D71B4CB0A89).
-define(LOW_BIT_SQUARES,
        {0, 1, 48, 2, 57, 49, 28, 3, 61, 58, 50, 42, 38, 29, 17, 4,
         62, 55, 59, 36, 53, 51, 43, 22, 45, 39, 33, 30, 24, 18, 12, 5,
         63, 47, 56, 27, 60, 41, 37, 16, 54, 35, 52, 21, 44, 32, 23, 11,
         46, 26, 40, 15, 34, 20, 31, 10, 25, 14, 19, 9, 13, 8, 7, 6}).

%% The opaque Gleam types use bare BEAM integers at runtime.
identity(Value) -> Value.
empty() -> 0.
low_bits(Bits) -> Bits band ?MASK_64.
square_mask(Square) -> 1 bsl Square.
contains(Bits, Square) -> Bits band (1 bsl Square) =/= 0.
overlaps(A, B) -> A band B =/= 0.
difference(A, B) -> A band (bnot B).
count(Bits) -> count(Bits, 0).
count(0, Total) -> Total;
count(Bits, Total) -> count(Bits band (Bits - 1), Total + 1).

first(0) -> {error, nil};
first(Bits) -> {ok, low_square(Bits)}.

squares(0) -> [];
squares(Bits) -> [low_square(Bits) | squares(Bits band (Bits - 1))].

fold_squares(0, Acc, _) -> Acc;
fold_squares(Bits, Acc, Fold) ->
    fold_squares(Bits band (Bits - 1), Fold(Acc, low_square(Bits)), Fold).

any_square(0, _) -> false;
any_square(Bits, Check) ->
    Check(low_square(Bits)) orelse any_square(Bits band (Bits - 1), Check).

low_square(Bits) ->
    Lowest = Bits band (-Bits),
    Index = ((Lowest * ?LOW_BIT_SEQUENCE) band ?MASK_64) bsr 58,
    element(Index + 1, ?LOW_BIT_SQUARES).

pawn_targets(Side, Pawns, Occupied, Capturable) ->
    {Single, Double, Left, Right, _} = pawn_planes(Side, Pawns, Occupied, Capturable),
    Single bor Double bor Left bor Right.

count_pawn_targets(Side, Pawns, Occupied, Capturable) ->
    {Single, Double, Left, Right, LastRank} = pawn_planes(Side, Pawns, Occupied, Capturable),
    %% Count both capture directions separately when two pawns can attack
    %% the same square, and count four moves for each promotion.
    count(Single) + count(Double) + count(Left) + count(Right)
        + 3 * (count(Single band LastRank) + count(Left band LastRank)
               + count(Right band LastRank)).

pawn_planes(white, Pawns, Occupied, Capturable) ->
    Empty = bnot Occupied,
    Single = (Pawns bsl 8) band Empty band ?MASK_64,
    Double = ((Single band 16#0000000000FF0000) bsl 8) band Empty,
    Left = ((Pawns band ?NOT_FILE_A) bsl 7) band Capturable,
    Right = ((Pawns band ?NOT_FILE_H) bsl 9) band Capturable,
    {Single, Double, Left, Right, 16#FF00000000000000};
pawn_planes(black, Pawns, Occupied, Capturable) ->
    Empty = bnot Occupied,
    Single = (Pawns bsr 8) band Empty,
    Double = ((Single band 16#0000FF0000000000) bsr 8) band Empty,
    Left = ((Pawns band ?NOT_FILE_A) bsr 9) band Capturable,
    Right = ((Pawns band ?NOT_FILE_H) bsr 7) band Capturable,
    {Single, Double, Left, Right, 16#FF}.

shift_left(Bits, Distance) when Distance >= 0, Distance < 64 ->
    (Bits bsl Distance) band ?MASK_64;
shift_left(_, _) -> 0.

shift_right(Bits, Distance) when Distance >= 0, Distance < 64 ->
    Bits bsr Distance;
shift_right(_, _) -> 0.

square(Index) when Index >= 0, Index < 64 -> {ok, Index};
square(_) -> {error, nil}.

file(Square) -> Square band 7.
rank(Square) -> Square bsr 3.

offset(Square, Files, Ranks) ->
    File = file(Square) + Files,
    Rank = rank(Square) + Ranks,
    case File >= 0 andalso File < 8 andalso Rank >= 0 andalso Rank < 8 of
        true -> {ok, (Rank bsl 3) bor File};
        false -> {error, nil}
    end.

init() ->
    Rows = list_to_tuple([geometry(Square) || Square <- lists:seq(0, 63)]),
    persistent_term:put({?MODULE, geometry}, Rows).

attack_masks(Square) ->
    element(1, geometry_at(Square)).

slider_rays(Square) ->
    element(2, geometry_at(Square)).

slider_attacks(Square, Occupied, Diagonal, Orthogonal) ->
    {Diagonals, Orthogonals} = slider_rays(Square),
    ray_attacks(Diagonals, Occupied, Diagonal)
        orelse ray_attacks(Orthogonals, Occupied, Orthogonal).

ray_attacks(_, _, 0) -> false;
ray_attacks([], _, _) -> false;
ray_attacks([{Mask, Squares} | Rest], Occupied, Attackers) ->
    ((Mask band Attackers =/= 0) andalso first_hits(Squares, Occupied, Attackers))
        orelse ray_attacks(Rest, Occupied, Attackers).

first_hits([], _, _) -> false;
first_hits([Square | Rest], Occupied, Attackers) ->
    Bit = square_mask(Square),
    case Occupied band Bit of
        0 -> first_hits(Rest, Occupied, Attackers);
        _ -> Attackers band Bit =/= 0
    end.

slider_targets(Square, Occupied, Kind) ->
    {Diagonals, Orthogonals} = slider_rays(Square),
    case Kind of
        bishop -> ray_targets(Diagonals, Occupied);
        rook -> ray_targets(Orthogonals, Occupied);
        queen -> ray_targets(Diagonals, Occupied) bor ray_targets(Orthogonals, Occupied)
    end.

ray_targets(Rays, Occupied) ->
    lists:foldl(fun({Mask, Squares}, Targets) ->
        case Mask band Occupied of
            0 -> Targets bor Mask;
            _ -> Targets bor ray_prefix(Squares, Occupied, 0)
        end
    end, 0, Rays).

ray_prefix([], _, Mask) -> Mask;
ray_prefix([Square | Rest], Occupied, Mask) ->
    Bit = square_mask(Square),
    case Occupied band Bit of
        0 -> ray_prefix(Rest, Occupied, Mask bor Bit);
        _ -> Mask bor Bit
    end.

geometry_at(Square) ->
    element(Square + 1, persistent_term:get({?MODULE, geometry})).

geometry(Square) ->
    {leaper_masks(Square),
     {rays(Square, [{1, 1}, {1, -1}, {-1, 1}, {-1, -1}]),
      rays(Square, [{1, 0}, {-1, 0}, {0, 1}, {0, -1}])}}.

rays(Square, Directions) ->
    [ray(Square, File, Rank) || {File, Rank} <- Directions].

ray(Square, File, Rank) ->
    case offset(Square, File, Rank) of
        {ok, To} ->
            {Mask, Rest} = ray(To, File, Rank),
            {Mask bor square_mask(To), [To | Rest]};
        {error, nil} -> {0, []}
    end.

first_occupied([], _) -> {error, nil};
first_occupied([Square | Rest], Occupied) ->
    case contains(Occupied, Square) of
        true -> {ok, {Square, Rest}};
        false -> first_occupied(Rest, Occupied)
    end.

leaper_masks(Square) ->
    {destinations(Square, [{1, 2}, {2, 1}, {-1, 2}, {-2, 1},
                           {1, -2}, {2, -1}, {-1, -2}, {-2, -1}]),
     destinations(Square, [{1, 0}, {-1, 0}, {0, 1}, {0, -1},
                           {1, 1}, {-1, 1}, {1, -1}, {-1, -1}]),
     destinations(Square, [{-1, -1}, {1, -1}]),
     destinations(Square, [{-1, 1}, {1, 1}])}.

destinations(Square, Offsets) ->
    lists:foldl(fun({File, Rank}, Mask) ->
        case offset(Square, File, Rank) of
            {ok, To} -> Mask bor square_mask(To);
            {error, nil} -> Mask
        end
    end, 0, Offsets).
