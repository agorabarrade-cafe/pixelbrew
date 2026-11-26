defmodule AgoraPixelBrewWeb.PlayerSession do
  @moduledoc "Persistent, random player identity stored in a signed cookie session."
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    if get_session(conn, :player_token) do
      conn
    else
      token = :crypto.strong_rand_bytes(24) |> Base.url_encode64(padding: false)
      put_session(conn, :player_token, token)
    end
  end
end
