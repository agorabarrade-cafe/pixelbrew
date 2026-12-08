defmodule AgoraPixelBrew.Games.PublishedScore do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "published_scores" do
    belongs_to(:game, AgoraPixelBrew.Games.SavedGame)
    field(:public_name, :string)
    field(:score, :integer)
    field(:published_at, :utc_datetime_usec)
  end

  def changeset(score, attrs) do
    score
    |> cast(attrs, [:public_name])
    |> update_change(:public_name, &String.trim/1)
    |> validate_required([:public_name], message: "es obligatorio")
    |> validate_length(:public_name, max: 80, message: "usa hasta 80 caracteres")
  end
end
