defmodule AgoraPixelBrew.Games do
  @moduledoc "Public boundary for independent solo games and two-player rooms."

  alias AgoraPixelBrew.Games.Room
  @alphabet String.graphemes("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

  def solo_key(token), do: "S:#{token}"
  def room_key(code), do: "R:#{String.upcase(code)}"

  def open_solo(token, observer \\ nil) do
    code = solo_key(token)

    case Registry.lookup(AgoraPixelBrew.GameRegistry, code) do
      [] ->
        case start_room(code, token, :solo) do
          {:ok, _pid} -> :ok
          {:error, {:already_started, _pid}} -> :ok
          other -> return_error(other)
        end

      _ ->
        :ok
    end

    Room.via(code) |> GenServer.call({:join, token, observer})
  end

  def create_room(token) do
    code =
      :crypto.strong_rand_bytes(6)
      |> :binary.bin_to_list()
      |> Enum.map_join(fn byte -> Enum.at(@alphabet, rem(byte, length(@alphabet))) end)
    key = room_key(code)

    case start_room(key, token, :coop) do
      {:ok, _pid} -> {:ok, code}
      {:error, {:already_started, _pid}} -> create_room(token)
      error -> {:error, "No fue posible crear la sala: #{inspect(error)}"}
    end
  end

  def join_room(code, token, observer \\ nil) do
    key = room_key(code)

    if exists?(key) do
      GenServer.call(Room.via(key), {:join, token, observer})
    else
      {:error, "La sala no existe o ya se reinició el servidor."}
    end
  end

  def state(code, token), do: GenServer.call(Room.via(code), {:snapshot, token})
  def place(code, token, index), do: GenServer.call(Room.via(code), {:place, token, index})
  def reset(code, token), do: GenServer.call(Room.via(code), {:reset, token})
  def topic(code), do: Room.topic(code)

  defp exists?(code), do: Registry.lookup(AgoraPixelBrew.GameRegistry, code) != []

  defp start_room(code, owner, mode) do
    DynamicSupervisor.start_child(
      AgoraPixelBrew.RoomSupervisor,
      {Room, code: code, owner: owner, mode: mode}
    )
  end

  defp return_error(other), do: raise("No fue posible iniciar partida: #{inspect(other)}")
end
