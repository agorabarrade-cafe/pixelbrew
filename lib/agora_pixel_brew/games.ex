defmodule AgoraPixelBrew.Games do
  @moduledoc "Public boundary for independent solo games and two-player rooms."

  alias AgoraPixelBrew.Games.{Leaderboard, Room, Storage}
  @alphabet String.graphemes("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

  def solo_key(token), do: "S:" <> Base.url_encode64(Storage.digest(token), padding: false)
  def room_key(code), do: "R:#{String.upcase(code)}"

  def open_solo(token, observer \\ nil) do
    key = solo_key(token)
    digest = Storage.digest(token)

    with :ok <- ensure_room(key, digest, :solo) do
      call(key, {:join, digest, observer})
    end
  end

  def create_room(token) do
    code =
      :crypto.strong_rand_bytes(6)
      |> :binary.bin_to_list()
      |> Enum.map_join(fn byte -> Enum.at(@alphabet, rem(byte, length(@alphabet))) end)

    case start_room(room_key(code), Storage.digest(token), :coop, true) do
      {:ok, _pid} -> {:ok, code}
      {:error, :code_taken} -> create_room(token)
      {:error, {:already_started, _pid}} -> create_room(token)
      {:error, {:unavailable, message}} -> {:error, message}
      _ -> {:error, "No fue posible crear la sala."}
    end
  end

  def join_room(code, token, observer \\ nil) do
    key = room_key(code)
    digest = Storage.digest(token)

    with :ok <- ensure_room(key, digest, :coop) do
      call(key, {:join, digest, observer})
    end
  end

  def state(code, token), do: call(code, {:snapshot, Storage.digest(token)})
  def place(code, token, index), do: call(code, {:place, Storage.digest(token), index})
  def reset(code, token), do: call(code, {:reset, Storage.digest(token)})
  def save(code, token, attrs), do: call(code, {:save, Storage.digest(token), attrs})
  def profile(token), do: Storage.profile(Storage.digest(token))
  def contact_allowed?(token), do: Storage.contact_allowed?(Storage.digest(token))
  def revoke_contact(token), do: Storage.revoke_contact(Storage.digest(token))

  def publish_score(token, game_id, attrs),
    do: Leaderboard.publish(game_id, Storage.digest(token), attrs)

  def published_score?(game_id), do: Leaderboard.published?(game_id)
  def leaderboard(page \\ 1, size \\ 10), do: Leaderboard.list(page, size)
  def topic(code), do: Room.topic(code)

  defp ensure_room(key, owner, mode) do
    case Registry.whereis_name({AgoraPixelBrew.GameRegistry, key}) do
      :undefined ->
        case start_room(key, owner, mode, false) do
          {:ok, _pid} -> :ok
          {:error, {:already_started, _pid}} -> :ok
          {:error, {:unavailable, message}} -> {:error, message}
          _ -> {:error, "No fue posible abrir la partida. Intenta de nuevo."}
        end

      _ ->
        :ok
    end
  end

  defp start_room(code, owner, mode, new?) do
    DynamicSupervisor.start_child(
      AgoraPixelBrew.RoomSupervisor,
      {Room, code: code, owner: owner, mode: mode, new?: new?}
    )
  end

  defp call(key, message) do
    GenServer.call(Room.via(key), message, :infinity)
  catch
    :exit, _ -> {:error, "La partida no está disponible. Recarga para volver a abrirla."}
  end
end
