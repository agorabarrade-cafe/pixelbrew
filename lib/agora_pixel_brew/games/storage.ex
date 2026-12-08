defmodule AgoraPixelBrew.Games.Storage do
  import Ecto.Query
  alias AgoraPixelBrew.Repo
  alias AgoraPixelBrew.Games.{BoardState, ContactConsent, Profile, SavedGame}

  @unavailable "No fue posible acceder al guardado. Intenta de nuevo."
  @consent_version "whatsapp-competencias-promociones-v1"

  def digest(token), do: :crypto.hash(:sha256, token)

  def active(:solo, _code, digest) do
    read(fn ->
      Repo.one(
        from(g in SavedGame,
          join: p in assoc(g, :profile),
          where: g.active and g.mode == :solo and p.session_digest == ^digest
        )
      )
    end)
  end

  def active(:coop, code, _digest) do
    read(fn -> Repo.get_by(SavedGame, mode: :coop, active: true, room_code: code) end)
  end

  def profile(digest), do: read(fn -> Repo.get_by(Profile, session_digest: digest) end)

  def contact_allowed?(digest) do
    read(fn ->
      Repo.exists?(
        from(c in ContactConsent,
          join: p in Profile,
          on: p.id == c.profile_id,
          where: p.session_digest == ^digest and is_nil(c.revoked_at)
        )
      )
    end)
  end

  def revoke_contact(digest) do
    read(fn ->
      profile_ids = from(p in Profile, where: p.session_digest == ^digest, select: p.id)

      Repo.update_all(
        from(c in ContactConsent,
          where:
            c.profile_id in subquery(profile_ids) and
              is_nil(c.revoked_at)
        ),
        set: [revoked_at: DateTime.utc_now()]
      )

      :ok
    end)
  end

  def save_profile_and_game(digest, attrs, state) do
    transaction(fn ->
      profile = register_profile(digest, attrs)
      state.saved || insert_game(state, profile.id)
    end)
  end

  def update_game(saved, game, seats) do
    read(fn ->
      saved
      |> SavedGame.changeset(%{board_state: BoardState.encode(game), seats: seats})
      |> Repo.update(stale_error_field: :revision)
    end)
    |> write_result()
  end

  def reset(state, game) do
    transaction(fn ->
      state.saved
      |> SavedGame.changeset(%{active: false})
      |> Repo.update(stale_error_field: :revision)
      |> require_ok()

      insert_game(%{state | game: game}, state.saved.profile_id)
    end)
  end

  defp register_profile(digest, attrs) do
    changeset = Profile.changeset(%Profile{session_digest: digest}, attrs)

    case Repo.get_by(Profile, session_digest: digest) do
      nil ->
        inserted =
          Repo.insert(changeset,
            on_conflict: :nothing,
            conflict_target: :session_digest,
            returning: [:id]
          )
          |> require_ok()

        profile = Repo.get_by!(Profile, session_digest: digest)

        if profile.id == inserted.id and inserted.contact do
          Repo.insert(%ContactConsent{
            profile_id: profile.id,
            version: @consent_version,
            granted_at: DateTime.utc_now()
          })
          |> require_ok()
        end

        profile

      profile ->
        profile
    end
  end

  defp insert_game(state, profile_id) do
    code = if state.mode == :coop, do: String.replace_prefix(state.code, "R:", "")

    %SavedGame{}
    |> Ecto.Changeset.change(%{
      mode: state.mode,
      profile_id: if(state.mode == :solo, do: profile_id),
      room_code: code,
      seats: state.players,
      format_version: BoardState.version(),
      board_state: BoardState.encode(state.game)
    })
    |> Ecto.Changeset.unique_constraint(:profile_id)
    |> Ecto.Changeset.unique_constraint(:room_code)
    |> Repo.insert()
    |> require_ok()
  end

  defp require_ok({:ok, result}), do: result

  defp require_ok({:error, %Ecto.Changeset{data: %Profile{}} = changeset}),
    do: Repo.rollback(changeset)

  defp require_ok({:error, %Ecto.Changeset{data: %SavedGame{}} = changeset}),
    do: Repo.rollback(game_write_error(changeset))

  defp require_ok({:error, _}), do: Repo.rollback(@unavailable)

  defp transaction(fun) do
    case read(fn -> Repo.transaction(fun) end) do
      {:ok, result} -> result
      error -> error
    end
  end

  defp write_result({:ok, {:ok, saved}}), do: {:ok, saved}
  defp write_result({:ok, {:error, changeset}}), do: {:error, game_write_error(changeset)}
  defp write_result(error), do: error

  defp game_write_error(changeset) do
    conflict? =
      Enum.any?(changeset.errors, fn {_field, {_message, opts}} ->
        opts[:stale] || opts[:constraint] == :unique
      end)

    if conflict?, do: :conflict, else: @unavailable
  end

  defp read(fun) do
    {:ok, fun.()}
  rescue
    _ in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, @unavailable}
  end
end
