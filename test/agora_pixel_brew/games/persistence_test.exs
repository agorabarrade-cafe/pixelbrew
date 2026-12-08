defmodule AgoraPixelBrew.Games.PersistenceTest do
  use ExUnit.Case, async: false

  import Ecto.Query
  alias AgoraPixelBrew.{Games, Repo}
  alias AgoraPixelBrew.Games.{Profile, Room, SavedGame}

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(Repo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    :ok
  end

  test "a guest can register atomically, retry, revoke contact and resume after stopping Room" do
    {token, key} = solo()
    assert {:ok, %{saved: false}} = Games.state(key, token)

    assert {:error, %Ecto.Changeset{}} =
             Games.save(key, token, %{"name" => "Ana", "phone" => "123"})

    assert {:ok, nil} = Games.profile(token)
    refute Repo.exists?(SavedGame)

    assert :ok =
             Games.save(key, token, %{
               "name" => "Ana",
               "phone" => "+52 (55) 5555-0101",
               "contact" => "true"
             })

    assert {:ok, %Profile{phone: "+525555550101"} = profile} = Games.profile(token)
    assert {:ok, true} = Games.contact_allowed?(token)
    assert {:ok, :ok} = Games.revoke_contact(token)
    assert :ok = Games.save(key, token, %{"contact" => "true"})
    assert {:ok, false} = Games.contact_allowed?(token)
    assert Repo.aggregate(Profile, :count) == 1
    assert Repo.aggregate(SavedGame, :count) == 1
    refute inspect(profile) =~ profile.phone

    assert {:ok, _} = Games.place(key, token, 1)
    assert {:ok, saved} = Games.state(key, token)
    stop_room(key)
    assert {:ok, restored} = Games.open_solo(token, self())
    assert restored == saved

    assert :ok = Games.reset(key, token)
    assert {:ok, %{moves: 0, saved: true, game_id: next_id}} = Games.state(key, token)
    refute next_id == saved.game_id
    refute Repo.get!(SavedGame, saved.game_id).active
  end

  test "a stale write leaves the last board intact and retry works after refreshing its revision" do
    {token, key} = solo()
    assert :ok = Games.save(key, token, profile_attrs())
    assert {:ok, old} = Games.state(key, token)

    {1, nil} =
      Repo.update_all(from(g in SavedGame, where: g.id == ^old.game_id), inc: [revision: 1])

    assert {:error, _} = Games.place(key, token, 1)
    assert {:ok, ^old} = Games.state(key, token)
    assert {:ok, _} = Games.place(key, token, 1)
  end

  test "incompatible stored data is preserved and opening can be retried" do
    {token, key} = solo()
    assert :ok = Games.save(key, token, profile_attrs())
    assert {:ok, game} = Games.state(key, token)
    stop_room(key)
    row = from(g in SavedGame, where: g.id == ^game.game_id)
    assert {1, nil} = Repo.update_all(row, set: [format_version: 2])
    assert {:error, message} = Games.open_solo(token, self())
    assert message =~ "formato incompatible"
    assert Repo.get!(SavedGame, game.game_id).format_version == 2
    assert {1, nil} = Repo.update_all(row, set: [format_version: 1])
    assert {:ok, ^game} = Games.open_solo(token, self())
  end

  test "either cooperative seat can save and both seats and turns survive recreation" do
    one = token()
    two = token()
    assert {:ok, code} = Games.create_room(one)
    key = Games.room_key(code)
    assert {:ok, _} = Games.join_room(code, one, self())
    assert {:ok, _} = Games.join_room(code, two, self())
    assert {:ok, _} = Games.place(key, one, 0)
    assert {:error, _} = Games.save(key, token(), profile_attrs())
    assert :ok = Games.save(key, two, profile_attrs())
    assert {:ok, false} = Games.contact_allowed?(two)
    assert {:ok, nil} = Games.profile(one)
    stop_room(key)

    assert {:error, _} = Games.join_room(code, token(), self())
    assert {:ok, %{you: 1, ready: false, turn: 1}} = Games.join_room(code, two, self())
    assert {:ok, %{you: 0, ready: true, moves: 1}} = Games.join_room(code, one, self())
    assert {:ok, _} = Games.place(key, two, 1)
  end

  test "simultaneous moves on the same cell persist only one move" do
    {token, key} = solo()
    assert :ok = Games.save(key, token, profile_attrs())

    results = [1, 1] |> Task.async_stream(&Games.place(key, token, &1)) |> Enum.to_list()
    assert Enum.count(results, &match?({:ok, {:ok, _}}, &1)) == 1
    assert Enum.count(results, &match?({:ok, {:error, _}}, &1)) == 1
    assert {:ok, %{moves: 2}} = Games.state(key, token)
  end

  defp solo do
    token = token()
    key = Games.solo_key(token)
    assert {:ok, _} = Games.open_solo(token, self())
    assert {:ok, _} = Games.place(key, token, 0)
    {token, key}
  end

  defp token, do: "persistence-#{System.unique_integer([:positive])}"
  defp profile_attrs, do: %{"name" => "Ana", "phone" => "+525555550101"}
  defp stop_room(key), do: GenServer.stop(Room.via(key))
end
