defmodule AgoraPixelBrew.Games.RoomTest do
  use ExUnit.Case, async: false
  alias AgoraPixelBrew.Games
  alias AgoraPixelBrew.Games.{Engine, Room}

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(AgoraPixelBrew.Repo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    :ok
  end

  test "two different tokens share a room, enforce turns, and see the same game" do
    one = "player-one-#{System.unique_integer([:positive])}"
    two = "player-two-#{System.unique_integer([:positive])}"
    assert {:ok, code} = Games.create_room(one)
    assert {:ok, first} = Games.join_room(code, one, self())
    assert first.players == 1
    refute first.ready
    assert {:ok, second} = Games.join_room(code, two, self())
    assert second.ready
    assert second.you == 1
    key = Games.room_key(code)
    assert {:error, _} = Games.place(key, two, 0)
    assert {:ok, _} = Games.place(key, one, 0)
    assert {:error, _} = Games.place(key, one, 1)
    assert {:ok, _} = Games.place(key, two, 1)
    assert {:ok, updated_one} = Games.state(key, one)
    assert {:ok, updated_two} = Games.state(key, two)
    assert updated_one.board == updated_two.board
    assert updated_one.moves == 2
  end

  test "confirmed move notifications classify all five board outcomes" do
    token = "sound-outcomes"
    key = Games.solo_key(token)

    variants = [
      {:place, %{}, 0, 0},
      {:merge, %{1 => 1, 6 => 1}, 1, 0},
      {:special, %{1 => 1, 6 => 1, 8 => 1}, 1, 1},
      {:chain, %{0 => 1, 1 => 1, 6 => 1, 8 => 2, 13 => 2}, 2, 1},
      {:game_over, Map.new(0..35, &{&1, 2}) |> Map.delete(7), 0, 0}
    ]

    assert {:ok, _} = Games.open_solo(token)
    :ok = Phoenix.PubSub.subscribe(AgoraPixelBrew.PubSub, Games.topic(key))

    for {effect, tiles, merges, special_merges} <- variants do
      board = Enum.map(0..35, &Map.get(tiles, &1, 0))
      :sys.replace_state(Room.via(key), &%{&1 | game: %Engine{board: board}})

      assert {:ok, %{merges: ^merges, special_merges: ^special_merges}} =
               Games.place(key, token, 7)

      assert_receive {:room_move, ^key, ^effect}
    end
  end

  test "a third player cannot take a seat in a full room" do
    assert {:ok, code} = Games.create_room("first")
    assert {:ok, _} = Games.join_room(code, "first", self())
    assert {:ok, _} = Games.join_room(code, "second", self())
    assert {:error, _} = Games.join_room(code, "third", self())
  end

  test "solo mode never waits for another browser" do
    token = "solo-#{System.unique_integer([:positive])}"
    assert {:ok, state} = Games.open_solo(token, self())
    assert state.can_play
    assert {:ok, _} = Games.place(Games.solo_key(token), token, 0)
  end
end
