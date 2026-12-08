defmodule AgoraPixelBrewWeb.LeaderboardLive do
  use Phoenix.LiveView, layout: false, log: false

  alias AgoraPixelBrew.Games
  alias AgoraPixelBrewWeb.Layouts

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(status: :loading, next?: false) |> stream(:scores, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    all? = params["view"] == "all"
    page = if all?, do: page_number(params["page"]), else: 1
    size = if all?, do: 20, else: 10
    socket = assign(socket, page: page, size: size, all?: all?)

    if connected?(socket) do
      {:noreply, load_scores(socket)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("reload_scores", _, socket), do: {:noreply, load_scores(socket)}

  @impl true
  def handle_async(:scores, {:ok, {:ok, %{entries: entries, next?: next?}}}, socket) do
    {:noreply,
     socket
     |> assign(status: if(entries == [], do: :empty, else: :ready), next?: next?)
     |> stream(:scores, entries, reset: true)}
  end

  def handle_async(:scores, _failure, socket), do: {:noreply, assign(socket, status: :error)}

  defp load_scores(socket) do
    %{page: page, size: size} = socket.assigns

    socket
    |> assign(status: :loading, next?: false)
    |> stream(:scores, [], reset: true)
    |> start_async(:scores, fn -> Games.leaderboard(page, size) end)
  end

  defp page_number(value) when is_binary(value) do
    case Integer.parse(value) do
      {page, ""} when page > 0 and page <= 100_000_000 -> page
      _ -> 1
    end
  end

  defp page_number(_), do: 1

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <main id="leaderboard" class="shell ranking">
        <header class="header">
          <img class="brand-icon" src="/assets/sprites/moneda-cafe-128.png" width="48" height="48" alt="" />
          <h1>Clasificación <span>Ágora</span></h1>
        </header>
        <nav class="ranking-nav" aria-label="Vistas de la clasificación">
          <.link navigate="/" id="back-to-game">Volver al juego</.link>
          <.link :if={@all?} patch="/clasificacion" id="top-scores" class="secondary button-link">Top 10</.link>
          <.link :if={not @all?} patch="/clasificacion?view=all" id="all-scores" class="secondary button-link">Ver todos</.link>
        </nav>
        <h2>{if @all?, do: "Mejores marcas", else: "Top 10"}</h2>
        <p :if={@status == :loading} id="scores-loading" role="status">Cargando puntajes…</p>
        <p :if={@status == :empty} id="scores-empty" role="status">Aún no hay puntajes en esta página.</p>
        <div :if={@status == :error} id="scores-error">
          <p role="alert">No se pudo cargar la clasificación.</p>
          <button id="retry-scores" class="secondary" phx-click="reload_scores" type="button">Reintentar</button>
        </div>
        <table class="ranking-table" hidden={@status != :ready}>
          <thead>
            <tr><th scope="col">Pos.</th><th scope="col">Jugador</th><th scope="col">Puntaje</th></tr>
          </thead>
          <tbody id="scores" phx-update="stream">
            <%= for {id, entry} <- @streams.scores do %>
              <tr id={id}><td>{entry.rank}</td><td>{entry.name}</td><td>{entry.score}</td></tr>
            <% end %>
          </tbody>
        </table>
        <nav :if={@all? and (@status == :ready or @status == :empty)} class="ranking-nav" aria-label="Páginas">
          <.link :if={@page > 1} id="previous-scores" patch={"/clasificacion?view=all&page=#{@page - 1}"}>Anterior</.link>
          <span>Página {@page}</span>
          <.link :if={@next?} id="next-scores" patch={"/clasificacion?view=all&page=#{@page + 1}"}>Siguiente</.link>
        </nav>
      </main>
    </Layouts.app>
    """
  end
end
