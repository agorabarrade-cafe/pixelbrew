import Config

if prompt_ms = System.get_env("PROFILE_PROMPT_MS") do
  config :agora_pixel_brew, :profile_prompt_ms, String.to_integer(prompt_ms)
end

case config_env() do
  :test ->
    config :agora_pixel_brew, AgoraPixelBrew.Repo,
      url:
        System.get_env(
          "TEST_DATABASE_URL",
          "postgres://postgres:postgres@localhost/agora_pixel_brew_test"
        )

  :dev ->
    config :agora_pixel_brew, AgoraPixelBrew.Repo,
      url:
        System.get_env(
          "DATABASE_URL",
          "postgres://postgres:postgres@localhost/agora_pixel_brew_dev"
        )

  :prod ->
    config :agora_pixel_brew, AgoraPixelBrew.Repo,
      url: System.fetch_env!("DATABASE_URL"),
      pool_size: String.to_integer(System.get_env("POOL_SIZE", "10"))
end

if config_env() == :prod do
  secret = System.fetch_env!("SECRET_KEY_BASE")
  port = String.to_integer(System.get_env("PORT") || "4000")
  host = System.get_env("PHX_HOST") || "localhost"

  config :agora_pixel_brew, AgoraPixelBrewWeb.Endpoint,
    url: [
      host: host,
      port: if(System.get_env("PHX_HTTPS") == "true", do: 443, else: port),
      scheme: if(System.get_env("PHX_HTTPS") == "true", do: "https", else: "http")
    ],
    secret_key_base: secret,
    http: [ip: {0, 0, 0, 0}, port: port],
    server: true
end
