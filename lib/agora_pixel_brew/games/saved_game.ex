defmodule AgoraPixelBrew.Games.SavedGame do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "saved_games" do
    belongs_to(:profile, AgoraPixelBrew.Games.Profile)
    field(:mode, Ecto.Enum, values: [:solo, :coop])
    field(:room_code, :string)
    field(:seats, {:array, :binary}, redact: true)
    field(:active, :boolean, default: true)
    field(:format_version, :integer)
    field(:revision, :integer, default: 1)
    field(:board_state, :map)
    timestamps(type: :utc_datetime_usec)
  end

  def changeset(game, attrs) do
    game
    |> change(attrs)
    |> unique_constraint(:profile_id)
    |> unique_constraint(:room_code)
    |> optimistic_lock(:revision, &(&1 + 1))
  end
end
