import Config

config :agora_pixel_brew, AgoraPixelBrew.Repo, pool: Ecto.Adapters.SQL.Sandbox

config :agora_pixel_brew, AgoraPixelBrewWeb.Endpoint,
  server: false,
  http: [ip: {127, 0, 0, 1}, port: 4002]

config :logger, level: :warning
