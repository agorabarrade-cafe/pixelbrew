defmodule AgoraPixelBrew.Games.Room do
  @moduledoc "A single server-authoritative game process with monitored browser observers."
  use GenServer

  alias AgoraPixelBrew.Games.Engine
  @pubsub AgoraPixelBrew.PubSub

  def start_link(opts) do
    code = Keyword.fetch!(opts, :code)
    GenServer.start_link(__MODULE__, opts, name: via(code))
  end

  def via(code), do: {:via, Registry, {AgoraPixelBrew.GameRegistry, code}}
  def child_spec(opts), do: %{id: {__MODULE__, Keyword.fetch!(opts, :code)}, start: {__MODULE__, :start_link, [opts]}, restart: :transient}

  @impl true
  def init(opts) do
    token = Keyword.fetch!(opts, :owner)
    mode = Keyword.fetch!(opts, :mode)
    code = Keyword.fetch!(opts, :code)

    {:ok,
     %{
       code: code,
       mode: mode,
       players: [token],
       observers: %{},
       monitors: %{},
       game: Engine.new()
     }}
  end

  @impl true
  def handle_call({:join, token, observer}, _from, state) do
    case seat_or_claim(state.players, token, state.mode) do
      {:error, reason} ->
        {:reply, {:error, reason}, state}

      {:ok, players} ->
        state = %{state | players: players}
        state = monitor_observer(state, token, observer)
        publish(state)
        {:reply, {:ok, snapshot(state, token)}, state}
    end
  end

  def handle_call({:snapshot, token}, _from, state) do
    if token in state.players do
      {:reply, {:ok, snapshot(state, token)}, state}
    else
      {:reply, {:error, "No perteneces a esta partida."}, state}
    end
  end

  def handle_call({:place, token, index}, _from, state) do
    seat = Enum.find_index(state.players, &(&1 == token))

    cond do
      is_nil(seat) ->
        {:reply, {:error, "No perteneces a esta partida."}, state}

      not ready?(state) ->
        {:reply, {:error, "Esperando que se conecte el otro jugador."}, state}

      state.mode == :coop and state.game.turn != seat ->
        {:reply, {:error, "Es turno del otro jugador."}, state}

      true ->
        case Engine.place(state.game, index) do
          {:ok, game, meta} ->
            state = %{state | game: game}
            publish(state)
            {:reply, {:ok, meta}, state}

          {:error, message} ->
            {:reply, {:error, message}, state}
        end
    end
  end

  def handle_call({:reset, token}, _from, state) do
    if token in state.players do
      state = %{state | game: Engine.new()}
      publish(state)
      {:reply, :ok, state}
    else
      {:reply, {:error, "No perteneces a esta partida."}, state}
    end
  end

  @impl true
  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    case Map.pop(state.monitors, ref) do
      {nil, _monitors} ->
        {:noreply, state}

      {{token, pid}, monitors} ->
        remaining =
          state.observers
          |> Map.get(token, MapSet.new())
          |> MapSet.delete(pid)

        observers = Map.put(state.observers, token, remaining)
        state = %{state | observers: observers, monitors: monitors}
        publish(state)
        {:noreply, state}
    end
  end

  defp seat_or_claim(players, token, :solo) do
    if token in players, do: {:ok, players}, else: {:error, "Partida privada."}
  end

  defp seat_or_claim(players, token, :coop) do
    cond do
      token in players -> {:ok, players}
      length(players) < 2 -> {:ok, players ++ [token]}
      true -> {:error, "La sala ya tiene dos jugadores."}
    end
  end

  defp monitor_observer(state, _token, nil), do: state

  defp monitor_observer(state, token, pid) when is_pid(pid) do
    already? = MapSet.member?(Map.get(state.observers, token, MapSet.new()), pid)

    if already? do
      state
    else
      ref = Process.monitor(pid)
      observers = Map.update(state.observers, token, MapSet.new([pid]), &MapSet.put(&1, pid))
      %{state | observers: observers, monitors: Map.put(state.monitors, ref, {token, pid})}
    end
  end

  defp ready?(%{mode: :solo}), do: true

  defp ready?(state) do
    length(state.players) == 2 and
      Enum.all?(state.players, fn token ->
        MapSet.size(Map.get(state.observers, token, MapSet.new())) > 0
      end)
  end

  defp snapshot(state, token) do
    you = Enum.find_index(state.players, &(&1 == token))
    game = state.game
    ready = ready?(state)

    %{
      board: game.board,
      variants: game.variants,
      next_level: game.next_level,
      score: game.score,
      moves: game.moves,
      turn: game.turn,
      over: game.over,
      last: game.last,
      room: if(state.mode == :solo, do: nil, else: String.replace_prefix(state.code, "R:", "")),
      mode: state.mode,
      you: you,
      ready: ready,
      players: length(state.players),
      connected: Enum.map(state.players, fn player ->
        state.observers |> Map.get(player, MapSet.new()) |> MapSet.size() > 0
      end),
      can_play: ready and not game.over and (state.mode == :solo or game.turn == you)
    }
  end

  defp publish(state) do
    Phoenix.PubSub.broadcast(@pubsub, topic(state.code), {:room_updated, state.code})
  end

  def topic(code), do: "game:#{code}"
end
