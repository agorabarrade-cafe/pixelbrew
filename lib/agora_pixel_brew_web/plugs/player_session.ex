defmodule AgoraPixelBrewWeb.PlayerSession do
  @moduledoc "Persistent, random player identity stored in a signed cookie session."
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_session(conn, :player_token) do
      nil ->
        token = :crypto.strong_rand_bytes(24) |> Base.url_encode64(padding: false)
        conn |> put_session(:player_token, token) |> put_session(:persistent_player, true)

      _token ->
        if get_session(conn, :persistent_player),
          do: conn,
          else: put_session(conn, :persistent_player, true)
    end
  end
end
