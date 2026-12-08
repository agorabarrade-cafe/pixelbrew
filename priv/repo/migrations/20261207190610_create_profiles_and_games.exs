defmodule AgoraPixelBrew.Repo.Migrations.CreateProfilesAndGames do
  use Ecto.Migration

  def change do
    create table(:profiles, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:name, :string, null: false)
      add(:phone, :string, null: false)
      add(:session_digest, :binary, null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:profiles, [:session_digest]))

    create table(:contact_consents, primary_key: false) do
      add(:profile_id, references(:profiles, type: :uuid), primary_key: true)
      add(:version, :string, null: false)
      add(:granted_at, :utc_datetime_usec, null: false)
      add(:revoked_at, :utc_datetime_usec)
    end

    create table(:saved_games, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:profile_id, references(:profiles, type: :uuid))
      add(:mode, :string, null: false)
      add(:room_code, :string)
      add(:seats, {:array, :binary}, null: false)
      add(:active, :boolean, default: true, null: false)
      add(:format_version, :integer, null: false)
      add(:revision, :bigint, default: 1, null: false)
      add(:board_state, :map, null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:saved_games, [:profile_id], where: "active AND mode = 'solo'"))
    create(unique_index(:saved_games, [:room_code], where: "active AND mode = 'coop'"))

    create(
      constraint(:saved_games, :valid_game_identity,
        check: """
        (mode = 'solo' AND profile_id IS NOT NULL AND room_code IS NULL AND cardinality(seats) = 1)
        OR
        (mode = 'coop' AND profile_id IS NULL AND room_code IS NOT NULL AND cardinality(seats) BETWEEN 1 AND 2)
        """
      )
    )

    create(
      constraint(:saved_games, :positive_game_version,
        check: "format_version > 0 AND revision > 0"
      )
    )
  end
end
