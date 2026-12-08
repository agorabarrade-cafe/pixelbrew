defmodule AgoraPixelBrew.Games.Leaderboard do
  import Ecto.Query
  alias AgoraPixelBrew.Repo
  alias AgoraPixelBrew.Games.{BoardState, Profile, PublishedScore, SavedGame}

  @unavailable "La clasificación no está disponible. Intenta de nuevo."

  def publish(game_id, digest, attrs) do
    Repo.transaction(fn ->
      game =
        Repo.one(
          from(g in SavedGame,
            join: p in Profile,
            on: g.profile_id == p.id,
            where: g.id == ^game_id and g.mode == :solo and p.session_digest == ^digest,
            lock: "FOR UPDATE"
          )
        )

      case game do
        nil -> Repo.rollback("La partida no está disponible para publicar.")
        game -> publish_game(game, attrs)
      end
    end)
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, @unavailable}
  end

  def published?(game_id) do
    {:ok, Repo.exists?(from(s in PublishedScore, where: s.game_id == ^game_id))}
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, @unavailable}
  end

  def list(page, size) do
    offset = (page - 1) * size

    best =
      from(s in PublishedScore,
        join: g in assoc(s, :game),
        distinct: g.profile_id,
        order_by: [desc: s.score, asc: s.published_at, asc: s.id],
        select: %{id: s.id, name: s.public_name, score: s.score, published_at: s.published_at}
      )

    results =
      Repo.all(
        from(s in subquery(best),
          order_by: [desc: s.score, asc: s.published_at, asc: s.id],
          limit: ^(size + 1),
          offset: ^offset,
          select: %{id: s.id, name: s.name, score: s.score}
        )
      )

    {rows, remaining} = Enum.split(results, size)

    entries =
      rows
      |> Enum.with_index(offset + 1)
      |> Enum.map(fn {row, rank} -> Map.put(row, :rank, rank) end)

    {:ok, %{entries: entries, next?: remaining != []}}
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, @unavailable}
  end

  defp publish_game(game, attrs) do
    case Repo.get_by(PublishedScore, game_id: game.id) do
      %PublishedScore{} = existing -> existing
      nil -> insert_finished(game, attrs)
    end
  end

  defp insert_finished(%SavedGame{active: true} = game, attrs) do
    with {:ok, %{over: true, score: score}} <-
           BoardState.decode(game.format_version, game.board_state),
         {:ok, published} <-
           %PublishedScore{game_id: game.id, score: score, published_at: DateTime.utc_now()}
           |> PublishedScore.changeset(attrs)
           |> Repo.insert() do
      published
    else
      {:error, %Ecto.Changeset{} = changeset} -> Repo.rollback(changeset)
      _ -> Repo.rollback("Solo puedes publicar partidas individuales terminadas.")
    end
  end

  defp insert_finished(_, _), do: Repo.rollback("La partida ya no está activa.")
end
