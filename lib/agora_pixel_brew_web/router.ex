defmodule AgoraPixelBrewWeb.Router do
  use Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(AgoraPixelBrewWeb.PlayerSession)
    plug(:fetch_live_flash)
    plug(:put_root_layout, html: {AgoraPixelBrewWeb.Layouts, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
  end

  scope "/" do
    pipe_through(:browser)

    live_session :game do
      live("/clasificacion", AgoraPixelBrewWeb.LeaderboardLive, :index)
      live("/", AgoraPixelBrewWeb.GameLive, :solo)
      live("/s/:code", AgoraPixelBrewWeb.GameLive, :room)
    end
  end
end
