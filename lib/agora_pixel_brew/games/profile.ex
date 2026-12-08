defmodule AgoraPixelBrew.Games.Profile do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  schema "profiles" do
    field(:name, :string)
    field(:phone, :string, redact: true)
    field(:session_digest, :binary, redact: true)
    field(:contact, :boolean, virtual: true, default: false)
    timestamps(type: :utc_datetime_usec)
  end

  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [:name, :phone, :contact])
    |> update_change(:name, &String.trim/1)
    |> update_change(:phone, &String.replace(&1, ~r/[\s().-]/u, ""))
    |> validate_required([:name, :phone], message: "es obligatorio")
    |> validate_length(:name, max: 80, message: "usa hasta 80 caracteres")
    |> validate_format(:phone, ~r/\A\+[1-9][0-9]{7,14}\z/,
      message: "incluye el prefijo internacional"
    )
    |> unique_constraint(:session_digest)
  end
end
