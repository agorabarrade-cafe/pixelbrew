defmodule AgoraPixelBrew.Games.ContactConsent do
  use Ecto.Schema

  @primary_key {:profile_id, :binary_id, autogenerate: false}

  schema "contact_consents" do
    field(:version, :string)
    field(:granted_at, :utc_datetime_usec)
    field(:revoked_at, :utc_datetime_usec)
  end
end
