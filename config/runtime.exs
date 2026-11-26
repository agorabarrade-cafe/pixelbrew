import Config

if config_env() == :prod do
  secret = System.fetch_env!("SECRET_KEY_BASE")
  port = String.to_integer(System.get_env("PORT") || "4000")
  host = System.get_env("PHX_HOST") || "localhost"

  config :agora_pixel_brew, AgoraPixelBrewWeb.Endpoint,
    url: [host: host, port: if(System.get_env("PHX_HTTPS") == "true", do: 443, else: port), scheme: if(System.get_env("PHX_HTTPS") == "true", do: "https", else: "http")],
    secret_key_base: secret,
    http: [ip: {0, 0, 0, 0}, port: port],
    server: true
end
