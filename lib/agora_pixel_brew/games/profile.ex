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
    |> update_change(:phone, &normalize_phone/1)
    |> validate_required([:name, :phone], message: "es obligatorio")
    |> validate_length(:name, max: 80, message: "usa hasta 80 caracteres")
    |> validate_format(:phone, ~r/\A\+52[0-9]{10}\z/,
      message: "ingresa los 10 dígitos de tu teléfono"
    )
    |> unique_constraint(:session_digest)
  end

  defp normalize_phone(phone) do
    digits = String.replace(phone, ~r/\D/u, "")
    national = String.replace_prefix(digits, "52", "")
    "+52" <> national
  end
end
