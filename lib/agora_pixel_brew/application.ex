defmodule AgoraPixelBrew.Application do
  @moduledoc "Starts the HTTP endpoint and each independently supervised game room."
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      AgoraPixelBrew.Repo,
      {Phoenix.PubSub, name: AgoraPixelBrew.PubSub},
      {Registry, keys: :unique, name: AgoraPixelBrew.GameRegistry},
      {DynamicSupervisor, name: AgoraPixelBrew.RoomSupervisor, strategy: :one_for_one},
      AgoraPixelBrewWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: AgoraPixelBrew.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    AgoraPixelBrewWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
