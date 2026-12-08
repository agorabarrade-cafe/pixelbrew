defmodule AgoraPixelBrewWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :agora_pixel_brew

  @session_options [
    store: :cookie,
    key: "_agora_pixel_brew_session",
    signing_salt: "a3M2_session_signing",
    max_age: 365 * 24 * 60 * 60
  ]

  socket("/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: false
  )

  plug(Plug.Static,
    at: "/",
    from: :agora_pixel_brew,
    gzip: false,
    only: ~w(assets favicon.ico robots.txt)
  )

  plug(Plug.RequestId)
  plug(Plug.Telemetry, event_prefix: [:phoenix, :endpoint])

  plug(Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Jason
  )

  plug(Plug.MethodOverride)
  plug(Plug.Head)
  plug(Plug.Session, @session_options)
  plug(AgoraPixelBrewWeb.Router)
end
