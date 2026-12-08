defmodule AgoraPixelBrew.MixProject do
  use Mix.Project

  def project do
    [
      app: :agora_pixel_brew,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases()
    ]
  end

  def application do
    [
      mod: {AgoraPixelBrew.Application, []},
      extra_applications: [:logger, :runtime_tools, :crypto]
    ]
  end

  def cli do
    [preferred_envs: [precommit: :test]]
  end

  defp deps do
    [
      {:phoenix, "~> 1.8.0"},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_html, "~> 4.1"},
      {:plug_cowboy, "~> 2.7"},
      {:jason, "~> 1.4"},
      {:phoenix_ecto, "~> 4.6"},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, "~> 0.21"},
      {:lazy_html, ">= 0.1.0", only: :test}
    ]
  end

  defp aliases do
    [
      setup: ["deps.get", "assets.vendor"],
      "phx.server": ["assets.vendor", "phx.server"],
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      precommit: ["compile --warnings-as-errors", "test"],
      "assets.vendor": [&vendor_assets/1]
    ]
  end

  defp vendor_assets(_) do
    {output, status} = System.cmd("sh", ["scripts/vendor_assets.sh"], stderr_to_stdout: true)
    IO.write(output)
    if status != 0, do: Mix.raise("No se pudo generar el bundle de LiveView")
  end
end
