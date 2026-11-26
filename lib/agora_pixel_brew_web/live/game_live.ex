defmodule AgoraPixelBrewWeb.GameLive do
  use Phoenix.LiveView, layout: {AgoraPixelBrewWeb.Layouts, :app}

  alias AgoraPixelBrew.Games

  @sprite_names %{
    1 => {"grano-cafe", "Grano"},
    2 => {"cafeto", "Cafeto"},
    3 => {"costal-tostado", "Costal"},
    4 => {"molino-cafe", "Molino"},
    5 => {"maquina-espresso", "Máquina"},
    6 => {"brew-bar", "Brew Bar"},
    7 => {"agora-sucursal", "Ágora"}
  }

  @impl true
  def mount(params, session, socket) do
    token = session["player_token"]
    observer = if connected?(socket), do: self(), else: nil
    room_code = String.upcase(Map.get(params, "code", ""))

    valid_room? = Regex.match?(~r/^[A-HJ-NP-Z2-9]{6}$/, room_code)
    mode = if Map.has_key?(params, "code"), do: :coop, else: :solo
    key = if mode == :solo, do: Games.solo_key(token), else: Games.room_key(room_code)

    socket =
      assign(socket,
        player_token: token,
        game_key: key,
        game: nil,
        mode: mode,
        error: nil,
        notice: nil,
        show_rooms: false,
        show_help: false,
        show_specials: false
      )

    result =
      cond do
        mode == :coop and not valid_room? -> {:error, "El código de sala no es válido."}
        mode == :solo -> Games.open_solo(token, observer)
        true -> Games.join_room(room_code, token, observer)
      end

    case result do
      {:ok, state} ->
        if connected?(socket), do: Phoenix.PubSub.subscribe(AgoraPixelBrew.PubSub, Games.topic(key))
        {:ok, assign(socket, game: state)}

      {:error, message} ->
        {:ok, assign(socket, error: message)}
    end
  end

  @impl true
  def handle_event("place", %{"index" => raw_index}, socket) do
    case Integer.parse(raw_index) do
      {index, ""} ->
        case Games.place(socket.assigns.game_key, socket.assigns.player_token, index) do
          {:ok, _meta} -> {:noreply, assign(socket, notice: nil)}
          {:error, message} -> {:noreply, assign(socket, notice: message)}
        end

      _ ->
        {:noreply, assign(socket, notice: "Casilla inválida.")}
    end
  end

  def handle_event("restart", _params, socket) do
    case Games.reset(socket.assigns.game_key, socket.assigns.player_token) do
      :ok -> {:noreply, assign(socket, notice: "Partida reiniciada.")}
      {:error, message} -> {:noreply, assign(socket, notice: message)}
    end
  end

  def handle_event("create_room", _params, socket) do
    case Games.create_room(socket.assigns.player_token) do
      {:ok, code} -> {:noreply, push_navigate(socket, to: "/s/#{code}")}
      {:error, message} -> {:noreply, assign(socket, notice: message)}
    end
  end

  def handle_event("join_room", %{"code" => raw_code}, socket) do
    code = raw_code |> String.trim() |> String.upcase()

    if Regex.match?(~r/^[A-HJ-NP-Z2-9]{6}$/, code) do
      {:noreply, push_navigate(socket, to: "/s/#{code}")}
    else
      {:noreply, assign(socket, notice: "Introduce un código válido de 6 caracteres.")}
    end
  end

  def handle_event("toggle_rooms", _params, socket),
    do: {:noreply, update(socket, :show_rooms, &(!&1))}

  def handle_event("toggle_help", _params, socket),
    do: {:noreply, update(socket, :show_help, &(!&1))}

  def handle_event("toggle_variants", _params, socket),
    do: {:noreply, update(socket, :show_specials, &(!&1))}

  @impl true
  def handle_info({:room_updated, key}, %{assigns: %{game_key: key}} = socket) do
    case Games.state(key, socket.assigns.player_token) do
      {:ok, state} -> {:noreply, assign(socket, game: state)}
      {:error, message} -> {:noreply, assign(socket, error: message)}
    end
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <div class="shell">
      <header class="header">
        <div class="brand">
          <span class="logo" aria-hidden="true"><img src="/assets/sprites/moneda-cafe-64.png" alt="" /></span>
          <div>
            <div class="eyebrow">BARRA DE CAFÉ EN PIXELES</div>
            <h1>ÁGORA <span>PIXEL BREW</span></h1>
          </div>
        </div>
        <div class="edition">EDICIÓN <b>LIVEVIEW</b></div>
      </header>

      <main>
        <section class="welcome">
          <div class="welcome-copy">
            <h2>De un grano<br />a una <em>barra.</em></h2>
            <p>Combina piezas de café, construye una Brew Bar y comparte el tablero con otra persona desde su teléfono.</p>
          </div>
          <img class="hero-art" src="/assets/sprites/brew-bar-128.png" alt="Brew Bar en pixel art" />
        </section>

        <%= if @error do %>
          <section class="room-panel" role="alert">
            <p>{@error}</p>
            <a class="primary button-link" href="/">Volver a jugar</a>
          </section>
        <% else %>
          <div class="modes" role="group" aria-label="Modo de juego">
            <a class={"mode #{if @mode == :solo, do: "active", else: ""}"} href="/">✦ EN SOLITARIO</a>
            <button class={"mode #{if @mode == :coop, do: "active", else: ""}"} phx-click="toggle_rooms" type="button">⇄ DOS JUGADORES</button>
          </div>

          <section :if={@mode == :coop or @show_rooms} class="room-panel" aria-label="Sala multijugador">
            <%= if @mode == :coop do %>
              <div class="room-active">
                <div><small>SALA PRIVADA</small><strong>{@game.room}</strong></div>
                <button id="copy-invite" class="secondary" phx-hook="CopyInvite" type="button">COPIAR ENLACE</button>
              </div>
              <p class="room-status">
                <%= if @game.ready do %>
                  Ambos jugadores están conectados.
                <% else %>
                  Esperando al otro teléfono o su reconexión. Comparte el enlace de esta página.
                <% end %>
              </p>
              <p class="room-status">Eres el jugador {@game.you + 1} · {@game.players}/2 jugadores inscritos</p>
            <% else %>
              <div class="room-lobby">
                <button class="primary full" type="button" phx-click="create_room">+ CREAR SALA PRIVADA</button>
                <form class="join-line" phx-submit="join_room">
                  <input name="code" type="text" maxlength="6" autocomplete="off" autocapitalize="characters" aria-label="Código de sala" placeholder="CÓDIGO DE SALA" required />
                  <button class="secondary" type="submit">UNIRME</button>
                </form>
              </div>
            <% end %>
          </section>

          <section class="scoreboard" aria-label="Puntuación y próximo turno">
            <div class="stat"><span>PUNTUACIÓN</span><strong>{Integer.to_string(@game.score) |> String.pad_leading(4, "0")}</strong></div>
            <div class="stat"><span>MOVIMIENTOS</span><strong>{@game.moves}</strong></div>
            <div class="stat next-stat">
              <span>SIGUIENTE</span>
              <div class="next-piece"><img src={sprite(@game.next_level, false)} alt={tile_name(@game.next_level)} /></div>
            </div>
          </section>

          <div class="play-area">
            <div class="board-header">
              <span class="board-title">✺ TU BARRA <span>· 6 × 6</span></span>
              <span class="turn-indicator">{turn_status(@game)}</span>
            </div>
            <div class="board" role="grid" aria-label="Tablero de Ágora Pixel Brew">
              <%= for {level, index} <- Enum.with_index(@game.board) do %>
                <% special = Enum.at(@game.variants, index) %>
                <button
                  id={"cell-#{index}"}
                  type="button"
                  role="gridcell"
                  class={["cell", level > 0 && "filled", special && "fused"]}
                  phx-click="place"
                  phx-value-index={index}
                  disabled={not @game.can_play or level != 0}
                  aria-label={cell_label(index, level, special)}
                >
                  <img :if={level > 0} src={sprite(level, special)} alt={tile_name(level)} draggable="false" />
                </button>
              <% end %>
            </div>
            <div class="board-foot">
              <span><span class="pulse">●</span> {connection_label(@game)}</span>
              <span id="game-message" aria-live="polite">{@notice || @game.last}</span>
            </div>
          </div>

          <div class="special-guide">
            <img src="/assets/sprites/cafeto-fusion-64.png" alt="Cafeto especial con cerezas amarillas" />
            <span><strong>FUSIONES:</strong> 3 piezas exactas → <strong>normal</strong>. 4 o más → <strong>especial</strong> (otro color, sin bordes adicionales).</span>
          </div>

          <div class="action-row">
            <button class="secondary restart" phx-click="restart" type="button">↺ NUEVA PARTIDA</button>
            <button class="secondary" phx-click="toggle_help" type="button">? CÓMO JUGAR</button>
          </div>

          <section :if={@show_help} class="how-panel">
            <strong>REGLAS RÁPIDAS</strong>
            <p>Coloca la siguiente pieza en una casilla vacía. Cuando 3 o más piezas iguales quedan conectadas horizontal o verticalmente, se transforman en la siguiente pieza en el lugar que tocaste.</p>
            <p>Exactamente 3 producen la versión normal. 4 o más producen la versión especial del siguiente nivel. Las fusiones encadenadas se evalúan una por una y pueden volver a producir piezas normales.</p>
            <p>En pareja, ambos comparten una sola aldea y alternan turnos. Si se desconecta un teléfono, la partida se pausa hasta que regrese.</p>
          </section>

          <section class="evolution">
            <div class="evo-title">DE GRANO A CAFETERÍA <span>7 NIVELES · 2 VERSIONES</span></div>
            <div class="variant-toggle">
              <button class={if(!@show_specials, do: "selected", else: "")} aria-pressed={not @show_specials} phx-click="toggle_variants" type="button">NORMAL</button>
              <button class={if(@show_specials, do: "selected", else: "")} aria-pressed={@show_specials} phx-click="toggle_variants" type="button">ESPECIAL 4+</button>
            </div>
            <div class="evo-tiles">
              <%= for level <- 1..7 do %>
                <div class="evo-tile">
                  <div class="evo-art"><img src={sprite(level, @show_specials)} alt={tile_name(level)} /></div>
                  <small>{tile_name(level)}</small>
                </div>
              <% end %>
            </div>
          </section>
        <% end %>
      </main>

      <section class="collectibles">
        <div class="evo-title">COLECCIÓN DE ÁGORA <span>ASSETS EXTRA</span></div>
        <div class="collectible-row">
          <img src="/assets/sprites/espresso-64.png" alt="Espresso" />
          <img src="/assets/sprites/v60-64.png" alt="V60" />
          <img src="/assets/sprites/barista-64.png" alt="Barista" />
          <img src="/assets/sprites/moneda-cafe-64.png" alt="Moneda de café" />
          <img src="/assets/sprites/croissant-64.png" alt="Croissant" />
        </div>
        <p>Personajes y objetos preparados para futuras mecánicas.</p>
      </section>
      <footer>ÁGORA PIXEL BREW <span>·</span> ELIXIR + PHOENIX LIVEVIEW</footer>
    </div>
    """
  end

  defp sprite(level, special) do
    {basename, _name} = Map.fetch!(@sprite_names, level)
    suffix = if special, do: "-fusion", else: ""
    "/assets/sprites/#{basename}#{suffix}-64.png"
  end

  defp tile_name(level) do
    {_basename, name} = Map.fetch!(@sprite_names, level)
    name
  end

  defp cell_label(index, 0, _special), do: "Fila #{div(index, 6) + 1}, columna #{rem(index, 6) + 1}: casilla vacía"
  defp cell_label(index, level, special) do
    "Fila #{div(index, 6) + 1}, columna #{rem(index, 6) + 1}: #{tile_name(level)}#{if special, do: ", especial", else: ""}"
  end

  defp turn_status(%{over: true}), do: "FIN DE PARTIDA"
  defp turn_status(%{mode: :solo}), do: "TURNO LIBRE"
  defp turn_status(%{ready: false}), do: "ESPERANDO JUGADOR"
  defp turn_status(%{can_play: true}), do: "ES TU TURNO"
  defp turn_status(_), do: "TURNO DEL OTRO"

  defp connection_label(%{mode: :solo}), do: "MODO INDIVIDUAL"
  defp connection_label(%{ready: true}), do: "2 JUGADORES CONECTADOS"
  defp connection_label(_), do: "ESPERANDO CONEXIÓN"
end
