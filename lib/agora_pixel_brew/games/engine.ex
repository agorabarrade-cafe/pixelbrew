defmodule AgoraPixelBrew.Games.Engine do
  @moduledoc """
  Pure rules for the 6x6 board. A merge of exactly 3 makes a normal piece;
  a merge of 4 or more makes the special colour variant. Every chain is
  evaluated independently. The resulting tile is always in the tapped cell.
  """

  @size 6
  @cell_count @size * @size
  @max_level 7

  defstruct board: List.duplicate(0, @cell_count),
            variants: List.duplicate(false, @cell_count),
            next_level: 1,
            score: 0,
            moves: 0,
            turn: 0,
            over: false,
            last: "Toca una casilla para comenzar."

  @type t :: %__MODULE__{}

  @spec new() :: t()
  def new do
    %__MODULE__{next_level: random_piece()}
  end

  @spec random_piece() :: 1..2
  def random_piece, do: random_piece(0)

  defp random_piece(highest_level) do
    thresholds =
      case highest_level do
        level when level >= 5 -> [60, 85, 96, 99]
        4 -> [68, 90, 98]
        3 -> [75, 95]
        _ -> [83]
      end

    roll = :rand.uniform(100)
    1 + Enum.count(thresholds, &(&1 < roll))
  end

  @spec place(t(), integer(), 1..7 | nil) :: {:ok, t(), map()} | {:error, String.t()}
  def place(%__MODULE__{} = game, index, next_level \\ nil) do
    cond do
      not is_integer(index) or index < 0 or index >= @cell_count ->
        {:error, "Casilla inválida."}

      game.over ->
        {:error, "La partida terminó."}

      Enum.at(game.board, index) != 0 ->
        {:error, "Esa casilla está ocupada."}

      true ->
        placed = game.next_level
        board = List.replace_at(game.board, index, placed)
        variants = List.replace_at(game.variants, index, false)
        base_score = game.score + 5 * pow3(placed - 1)

        {board, variants, score, merges, special_merges} =
          merge_at(board, variants, index, base_score, 0, 0)

        over = Enum.all?(board, &(&1 != 0))

        last =
          cond do
            merges > 0 and Enum.at(variants, index) ->
              "¡FUSIÓN ESPECIAL! La última fusión fue de 4 o más piezas."

            merges > 0 ->
              "¡#{merges} fusión(es)! La última fusión fue de 3 piezas: versión normal."

            over ->
              "Sin espacio. ¡Partida terminada!"

            true ->
              "Pieza colocada. Busca grupos de tres."
          end

        last = if over, do: "#{last} Puntuación final: #{score}.", else: last

        updated = %{
          game
          | board: board,
            variants: variants,
            next_level: next_level || random_piece(Enum.max(board)),
            score: score,
            moves: game.moves + 1,
            turn: 1 - game.turn,
            over: over,
            last: last
        }

        {:ok, updated,
         %{merges: merges, special_merges: special_merges, index: index, placed: placed}}
    end
  end

  @spec neighbors(non_neg_integer()) :: [non_neg_integer()]
  def neighbors(index) when is_integer(index) and index >= 0 and index < @cell_count do
    row = div(index, @size)
    col = rem(index, @size)

    []
    |> maybe_add(row > 0, index - @size)
    |> maybe_add(row < @size - 1, index + @size)
    |> maybe_add(col > 0, index - 1)
    |> maybe_add(col < @size - 1, index + 1)
  end

  @spec connected([integer()], non_neg_integer()) :: MapSet.t()
  def connected(board, origin) do
    level = Enum.at(board, origin)
    visit(board, level, [origin], MapSet.new([origin]))
  end

  defp visit(_board, _level, [], visited), do: visited

  defp visit(board, level, [current | pending], visited) do
    {pending, visited} =
      Enum.reduce(neighbors(current), {pending, visited}, fn neighbor, {todo, seen} ->
        if not MapSet.member?(seen, neighbor) and Enum.at(board, neighbor) == level do
          {[neighbor | todo], MapSet.put(seen, neighbor)}
        else
          {todo, seen}
        end
      end)

    visit(board, level, pending, visited)
  end

  defp merge_at(board, variants, index, score, merges, special_merges) do
    level = Enum.at(board, index)

    if level < @max_level do
      group = connected(board, index)
      count = MapSet.size(group)

      if count >= 3 do
        special? = count > 3

        {board, variants} =
          Enum.reduce(group, {board, variants}, fn cell, {cells, flags} ->
            {List.replace_at(cells, cell, 0), List.replace_at(flags, cell, false)}
          end)

        board = List.replace_at(board, index, level + 1)
        variants = List.replace_at(variants, index, special?)
        score = score + 15 * count * pow3(level - 1)

        merge_at(
          board,
          variants,
          index,
          score,
          merges + 1,
          special_merges + if(special?, do: 1, else: 0)
        )
      else
        {board, variants, score, merges, special_merges}
      end
    else
      {board, variants, score, merges, special_merges}
    end
  end

  defp maybe_add(list, true, value), do: [value | list]
  defp maybe_add(list, false, _value), do: list
  defp pow3(n), do: Integer.pow(3, n)
end
