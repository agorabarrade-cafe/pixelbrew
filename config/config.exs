import Config

config :agora_pixel_brew, ecto_repos: [AgoraPixelBrew.Repo]
config :agora_pixel_brew, AgoraPixelBrew.Repo, log: false

config :agora_pixel_brew, AgoraPixelBrewWeb.Endpoint,
  url: [host: "localhost"],
  render_errors: [formats: [html: AgoraPixelBrewWeb.ErrorHTML], layout: false],
  pubsub_server: AgoraPixelBrew.PubSub,
  live_view: [signing_salt: "a3M2Tpb4"],
  secret_key_base: String.duplicate("only_for_local_development_12345", 3),
  http: [ip: {0, 0, 0, 0}, port: 4000],
  server: true

config :phoenix, :filter_parameters, ["password", "phone", "token", "digest"]
config :phoenix, :json_library, Jason
import_config "#{config_env()}.exs"
