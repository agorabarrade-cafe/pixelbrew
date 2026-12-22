defmodule AgoraPixelBrew.Games.Room do
  @moduledoc "A single server-authoritative game process with monitored browser observers."
  use GenServer

  alias AgoraPixelBrew.Games.{BoardState, Engine, Storage}
  @pubsub AgoraPixelBrew.PubSub

  def start_link(opts) do
    code = Keyword.fetch!(opts, :code)
    GenServer.start_link(__MODULE__, opts, name: via(code))
  end

  def via(code), do: {:via, Registry, {AgoraPixelBrew.GameRegistry, code}}

  def child_spec(opts),
    do: %{
      id: {__MODULE__, Keyword.fetch!(opts, :code)},
      start: {__MODULE__, :start_link, [opts]},
      restart: :temporary
    }

  @impl true
  def init(opts) do
    token = Keyword.fetch!(opts, :owner)
    mode = Keyword.fetch!(opts, :mode)
    code = Keyword.fetch!(opts, :code)

    state = %{
      code: code,
      mode: mode,
      players: [token],
      observers: %{},
      monitors: %{},
      game: Engine.new(),
      saved: nil
    }

    new? = Keyword.get(opts, :new?, false)

    case Storage.active(mode, String.replace_prefix(code, "R:", ""), token) do
      {:ok, nil} when mode == :solo or new? ->
        {:ok, state}

      {:ok, nil} ->
        {:stop, {:unavailable, "La sala no existe."}}

      {:ok, _} when new? ->
        {:stop, :code_taken}

      {:ok, saved} ->
        case BoardState.decode(saved.format_version, saved.board_state) do
          {:ok, game} -> {:ok, %{state | saved: saved, players: saved.seats, game: game}}
          {:error, message} -> {:stop, {:unavailable, message}}
        end

      {:error, message} ->
        {:stop, {:unavailable, message}}
    end
  end

  @impl true
  def handle_call({:join, token, observer}, _from, state) do
    with {:ok, players} <- seat_or_claim(state.players, token, state.mode),
         {:ok, saved} <- persist_seats(state, players) do
      state = %{state | players: players, saved: saved}
      state = monitor_observer(state, token, observer)
      publish(state)
      {:reply, {:ok, snapshot(state, token)}, state}
    else
      {:error, reason} -> write_failed(state, reason)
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
        with {:ok, game, meta} <- Engine.place(state.game, index),
             {:ok, saved} <- persist(state, game, state.players) do
          state = %{state | game: game, saved: saved}
          publish_move(state, meta)
          {:reply, {:ok, meta}, state}
        else
          {:error, message} -> write_failed(state, message)
        end
    end
  end

  def handle_call({:save, token, attrs}, _from, state) do
    cond do
      token not in state.players ->
        {:reply, {:error, "No perteneces a esta partida."}, state}

      state.game.moves == 0 ->
        {:reply, {:error, "Haz una jugada antes de guardar."}, state}

      true ->
        case Storage.save_profile_and_game(token, attrs, state) do
          {:ok, saved} ->
            state = %{state | saved: saved}
            publish(state)
            {:reply, :ok, state}

          {:error, reason} ->
            write_failed(state, reason)
        end
    end
  end

  def handle_call({:reset, token}, _from, state) do
    if token in state.players do
      game = Engine.new()
      result = if state.saved, do: Storage.reset(state, game), else: {:ok, nil}

      case result do
        {:ok, saved} ->
          state = %{state | game: game, saved: saved}
          publish(state)
          {:reply, :ok, state}

        {:error, reason} ->
          write_failed(state, reason)
      end
    else
      {:reply, {:error, "No perteneces a esta partida."}, state}
    end
  end

  defp write_failed(state, :conflict) do
    code = String.replace_prefix(state.code, "R:", "")

    state =
      with {:ok, %{board_state: board, format_version: version} = saved} <-
             Storage.active(state.mode, code, hd(state.players)),
           {:ok, game} <- BoardState.decode(version, board) do
        refreshed = %{state | saved: saved, players: saved.seats, game: game}
        publish(refreshed)
        refreshed
      else
        _ -> state
      end

    {:reply, {:error, "La partida recibió otro cambio. Intenta de nuevo."}, state}
  end

  defp write_failed(state, reason), do: {:reply, {:error, reason}, state}

  defp persist_seats(%{players: players, saved: saved}, players), do: {:ok, saved}
  defp persist_seats(state, players), do: persist(state, state.game, players)

  defp persist(%{saved: nil}, _game, _players), do: {:ok, nil}
  defp persist(state, game, players), do: Storage.update_game(state.saved, game, players)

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
      game_id: if(state.saved, do: state.saved.id),
      saved: not is_nil(state.saved),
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
      connected:
        Enum.map(state.players, fn player ->
          state.observers |> Map.get(player, MapSet.new()) |> MapSet.size() > 0
        end),
      can_play: ready and not game.over and (state.mode == :solo or game.turn == you)
    }
  end

  defp publish(state) do
    Phoenix.PubSub.broadcast(@pubsub, topic(state.code), {:room_updated, state.code})
  end

  defp publish_move(state, meta) do
    effect = move_effect(state.game.over, meta)
    Phoenix.PubSub.broadcast(@pubsub, topic(state.code), {:room_move, state.code, effect})
  end

  defp move_effect(true, _meta), do: :game_over
  defp move_effect(false, %{merges: merges}) when merges >= 2, do: :chain
  defp move_effect(false, %{special_merges: special}) when special > 0, do: :special
  defp move_effect(false, %{merges: 1}), do: :merge
  defp move_effect(false, _meta), do: :place

  def topic(code), do: "game:#{code}"
end
