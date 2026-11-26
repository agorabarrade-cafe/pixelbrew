defmodule AgoraPixelBrew.Games.EngineTest do
  use ExUnit.Case, async: true
  alias AgoraPixelBrew.Games.Engine

  defp seed(board_cells, next_level \\ 1) do
    board = Enum.reduce(board_cells, List.duplicate(0, 36), fn {pos, level}, b -> List.replace_at(b, pos, level) end)
    %{Engine.new() | board: board, next_level: next_level}
  end

  test "a group of exactly 3 yields a normal level-2 tile" do
    game = seed([{0, 1}, {1, 1}])
    assert {:ok, after_move, %{merges: 1, special_merges: 0}} = Engine.place(game, 2, 1)
    assert Enum.at(after_move.board, 2) == 2
    refute Enum.at(after_move.variants, 2)
    assert Enum.at(after_move.board, 0) == 0
    assert Enum.at(after_move.board, 1) == 0
    assert after_move.moves == 1
  end

  test "a group of 4 yields the level-2 special-colour tile" do
    game = seed([{0, 1}, {1, 1}, {6, 1}])
    assert {:ok, after_move, %{merges: 1, special_merges: 1}} = Engine.place(game, 7, 1)
    assert Enum.at(after_move.board, 7) == 2
    assert Enum.at(after_move.variants, 7)
    assert after_move.score == 5 + 4 * 15
  end

  test "special tile can chain into a normal tile when the next group is three" do
    game = seed([{0, 1}, {1, 1}, {6, 1}, {8, 2}, {13, 2}])
    assert {:ok, after_move, %{merges: 2, special_merges: 1}} = Engine.place(game, 7, 1)
    assert Enum.at(after_move.board, 7) == 3
    refute Enum.at(after_move.variants, 7)
  end

  test "fusion cannot cross a board edge" do
    game = seed([{5, 1}, {6, 1}])
    assert {:ok, after_move, %{merges: 0}} = Engine.place(game, 7, 1)
    assert Enum.at(after_move.board, 5) == 1
  end

  test "occupied cells and invalid indices are rejected" do
    game = seed([{0, 1}])
    assert {:error, _} = Engine.place(game, 0, 1)
    assert {:error, _} = Engine.place(game, -1, 1)
    assert {:error, _} = Engine.place(game, 36, 1)
  end

  test "level seven does not fuse past the highest stage" do
    game = seed([{0, 7}, {1, 7}], 7)
    assert {:ok, after_move, %{merges: 0}} = Engine.place(game, 2, 1)
    assert Enum.at(after_move.board, 2) == 7
  end
end
