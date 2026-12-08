defmodule AgoraPixelBrew.Games.BoardState do
  alias AgoraPixelBrew.Games.Engine

  def version, do: 1

  def encode(game),
    do: Map.new(Map.from_struct(game), fn {key, value} -> {Atom.to_string(key), value} end)

  def decode(1, %{
        "board" => board,
        "variants" => variants,
        "next_level" => level,
        "score" => score,
        "moves" => moves,
        "turn" => turn,
        "over" => over,
        "last" => last
      })
      when is_list(board) and length(board) == 36 and is_list(variants) and length(variants) == 36 and
             is_integer(level) and level in 1..5 and is_integer(score) and score >= 0 and
             is_integer(moves) and moves >= 0 and turn in [0, 1] and is_boolean(over) and
             is_binary(last) and byte_size(last) <= 512 do
    valid_cells? =
      Enum.zip(board, variants)
      |> Enum.all?(fn {cell, special} ->
        is_integer(cell) and cell in 0..7 and is_boolean(special) and (not special or cell > 1)
      end)

    if valid_cells? and over == Enum.all?(board, &(&1 != 0)) and turn == rem(moves, 2) do
      {:ok,
       %Engine{
         board: board,
         variants: variants,
         next_level: level,
         score: score,
         moves: moves,
         turn: turn,
         over: over,
         last: last
       }}
    else
      decode(nil, nil)
    end
  end

  def decode(_, _), do: {:error, "La partida guardada tiene un formato incompatible."}
end
