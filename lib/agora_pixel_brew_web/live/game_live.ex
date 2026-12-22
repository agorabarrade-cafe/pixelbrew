defmodule AgoraPixelBrewWeb.GameLive do
  use Phoenix.LiveView, layout: false, log: false

  alias AgoraPixelBrew.Games
  alias AgoraPixelBrew.Games.{Profile, PublishedScore}
  alias AgoraPixelBrewWeb.Layouts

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
        show_specials: false,
        profile_registered?: false,
        contact_allowed?: false,
        profile_dialog?: false,
        profile_dismissed?: false,
        profile_form: profile_form(),
        profile_error: nil,
        published?: false,
        score_dialog?: false,
        score_form: score_form(),
        score_error: nil,
        profile_prompt_ms: Application.get_env(:agora_pixel_brew, :profile_prompt_ms, 120_000)
      )

    result =
      cond do
        mode == :coop and not valid_room? -> {:error, "El código de sala no es válido."}
        mode == :solo -> Games.open_solo(token, observer)
        true -> Games.join_room(room_code, token, observer)
      end

    case result do
      {:ok, state} ->
        if connected?(socket),
          do: Phoenix.PubSub.subscribe(AgoraPixelBrew.PubSub, Games.topic(key))

        {:ok,
         socket
         |> assign(:game, state)
         |> refresh_profile()
         |> refresh_publication(state)
         |> maybe_prompt(state.over)}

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

  def handle_event("open_profile", _, socket) do
    {:noreply, open_profile(socket)}
  end

  def handle_event("dismiss_profile", _, socket) do
    {:noreply,
     assign(socket,
       profile_dialog?: false,
       profile_dismissed?: true,
       profile_form: profile_form(),
       profile_error: nil
     )}
  end

  def handle_event("profile_timer", _, socket), do: {:noreply, maybe_prompt(socket, true)}

  def handle_event("profile_reconnect", params, socket) do
    token = socket.assigns.player_token

    reopened =
      case socket.assigns.mode do
        :solo ->
          Games.open_solo(token, self())

        :coop ->
          Games.join_room(String.replace_prefix(socket.assigns.game_key, "R:", ""), token, self())
      end

    case reopened do
      {:ok, game} ->
        Phoenix.PubSub.unsubscribe(AgoraPixelBrew.PubSub, Games.topic(socket.assigns.game_key))
        Phoenix.PubSub.subscribe(AgoraPixelBrew.PubSub, Games.topic(socket.assigns.game_key))

        socket =
          socket
          |> assign(game: game, error: nil)
          |> refresh_profile()
          |> refresh_publication(game)

        draft = params["draft"]
        was_open? = socket.assigns.profile_dialog? or is_map(draft)
        dismissed? = socket.assigns.profile_dismissed? or params["dismissed"] == true
        socket = assign(socket, :profile_dismissed?, dismissed?)

        socket =
          cond do
            was_open? and game.saved and socket.assigns.profile_registered? ->
              confirm_save(socket)

            params["dismissed"] == true ->
              assign(socket, profile_dialog?: false, profile_form: profile_form())

            was_open? and is_map(draft) and not is_nil(draft["name"]) ->
              socket |> open_profile() |> assign(:profile_form, profile_form(draft))

            true ->
              maybe_prompt(socket, true)
          end

        {:noreply, socket}

      {:error, message} ->
        {:noreply, assign(socket, error: message)}
    end
  end

  def handle_event("save_profile", params, socket) do
    attrs = Map.get(params, "profile", %{})
    %{game_key: key, player_token: token} = socket.assigns

    case Games.save(key, token, attrs) do
      :ok ->
        case Games.state(key, token) do
          {:ok, game} ->
            {:noreply, socket |> assign(:game, game) |> refresh_profile() |> confirm_save()}

          {:error, message} ->
            {:noreply, assign(socket, profile_error: message)}
        end

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, profile_form: to_form(changeset), profile_error: nil)}

      {:error, message} ->
        {:noreply, assign(socket, profile_error: message)}
    end
  end

  def handle_event("revoke_contact", _, socket) do
    case Games.revoke_contact(socket.assigns.player_token) do
      {:ok, :ok} ->
        {:noreply,
         assign(socket, contact_allowed?: false, notice: "Retiraste tu autorización de contacto.")}

      {:error, message} ->
        {:noreply, assign(socket, notice: message)}
    end
  end

  def handle_event("open_score", _, socket) do
    if publishable?(socket.assigns) do
      {:noreply, assign(socket, score_dialog?: true, score_form: score_form(), score_error: nil)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("dismiss_score", _, socket),
    do: {:noreply, assign(socket, score_dialog?: false, score_error: nil)}

  def handle_event("publish_score", %{"published_score" => attrs}, socket) do
    case socket.assigns do
      %{score_dialog?: true, game: %{game_id: id, mode: :solo, over: true}} when is_binary(id) ->
        case Games.publish_score(socket.assigns.player_token, id, attrs) do
          {:ok, _score} ->
            {:noreply,
             assign(socket,
               published?: true,
               score_dialog?: false,
               score_error: nil,
               score_form: score_form(),
               notice: "Tu puntaje se registró en la clasificación."
             )}

          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply, assign(socket, score_form: to_form(changeset), score_error: nil)}

          {:error, message} ->
            {:noreply, assign(socket, score_error: message)}
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_rooms", _params, socket),
    do: {:noreply, update(socket, :show_rooms, &(!&1))}

  def handle_event("toggle_help", _params, socket),
    do: {:noreply, update(socket, :show_help, &(!&1))}

  def handle_event("toggle_variants", _params, socket),
    do: {:noreply, update(socket, :show_specials, &(!&1))}

  @impl true
  def handle_info({:room_updated, key}, %{assigns: %{game_key: key}} = socket),
    do: {:noreply, refresh_room(socket, key)}

  def handle_info({:room_move, key, effect}, %{assigns: %{game_key: key}} = socket),
    do: {:noreply, refresh_room(socket, key, effect)}

  def handle_info(_message, socket), do: {:noreply, socket}

  defp refresh_room(socket, key, effect \\ nil) do
    case Games.state(key, socket.assigns.player_token) do
      {:ok, state} ->
        socket = socket |> update_game(state) |> maybe_prompt(state.over)
        if effect, do: push_event(socket, "board-sound", %{effect: effect}), else: socket

      {:error, message} ->
        assign(socket, error: message)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
    <div class="shell">
      <aside id="profile-connection" phx-hook="ProfileConnection" phx-update="ignore"
        data-eligible={to_string(prompt_eligible?(assigns))} data-active={to_string(@game != nil and @game.ready and not @game.over)} data-prompt-ms={@profile_prompt_ms}>
        <p id="offline-status" class="offline-status" role="status" hidden>
          Se perdió la conexión. Podrás guardar cuando vuelva.
        </p>
      </aside>
      <header class="header">
        <img class="brand-icon" src="/assets/sprites/moneda-cafe-128.png" width="48" height="48" alt="" />
        <h1>Ágora <span>Pixel Brew</span></h1>
        <.link id="open-leaderboard" navigate="/clasificacion">Clasificación</.link>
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
            <button id="retry-game" class="primary" phx-click="profile_reconnect" type="button">Reintentar</button>
            <a :if={@mode == :coop} class="secondary button-link" href="/">Volver a jugar</a>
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
                <button id="copy-invite" class="secondary" phx-hook="CopyInvite" phx-update="ignore" type="button">COPIAR ENLACE</button>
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
            <div id="next-piece" class="stat next-stat" role="status" aria-atomic="true">
              <div class="next-copy">
                <span>SIGUIENTE</span>
                <b>{tile_name(@game.next_level)}</b>
              </div>
              <div class="next-piece"><img src={sprite(@game.next_level, false)} alt="" /></div>
            </div>
          </section>

          <div class="play-area">
            <div class="board-header">
              <span class="board-title">✺ TU BARRA <span>· 6 × 6</span></span>
              <span class="turn-indicator">{turn_status(@game)}</span>
              <button
                id="board-sound"
                class="board-sound"
                type="button"
                phx-hook="BoardSound"
                phx-update="ignore"
                aria-label="Sonido del tablero"
                aria-pressed="true"
                disabled
              >
                <.icon name="board-speaker" />
                <span>Sonido</span>
                <span class="board-sound-state" aria-hidden="true" data-sound-state>sí</span>
              </button>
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
            <button :if={publishable?(assigns)} id="open-score" type="button" class="primary" phx-click="open_score">Publicar puntaje</button>
            <p :if={@game.over and @published?} id="score-published" role="status">Puntaje registrado</p>
            <button :if={@game.moves > 0 and (not @game.saved or not @profile_registered?)} id="open-profile" class="primary" phx-click="open_profile" type="button">Guardar partida</button>
            <button :if={@contact_allowed?} id="revoke-contact" class="secondary" phx-click="revoke_contact" type="button">Retirar permiso de contacto</button>
            <button id="restart-game" class="secondary restart" phx-click="restart" type="button">↺ NUEVA PARTIDA</button>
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
    </div>

    <dialog :if={@profile_dialog?} id="profile-dialog" class="game-dialog" phx-hook="GameDialog" data-dismiss="dismiss_profile" aria-labelledby="profile-title">
      <h2 id="profile-title">Guarda tu partida</h2>
      <p :if={not @profile_registered?}>Usa el mismo navegador para recuperar tu partida.</p>
      <p :if={@profile_error} id="profile-error" role="alert">{@profile_error}</p>
      <p id="profile-offline" data-offline role="status" hidden>Se perdió la conexión. Podrás guardar cuando vuelva.</p>
      <.form for={@profile_form} id="save-profile-form" phx-submit="save_profile">
        <fieldset id="profile-fields" data-fields>
          <%= if not @profile_registered? do %>
            <.profile_input field={@profile_form[:name]} label="Nombre" type="text" autocomplete="name" />
            <label for={@profile_form[:phone].id}>Teléfono</label>
            <div class="phone-input">
              <span aria-hidden="true">+52</span>
              <input id={@profile_form[:phone].id} name={@profile_form[:phone].name}
                type="tel" inputmode="numeric" autocomplete="tel-national"
                value={phone_digits(@profile_form[:phone].value)} required
                aria-invalid={to_string(@profile_form[:phone].errors != [])}
                aria-describedby="profile_phone-errors" />
            </div>
            <div id="profile_phone-errors" aria-live="polite">
              <p :for={{message, _opts} <- @profile_form[:phone].errors}>{message}</p>
            </div>
            <label class="contact-choice">
              <input type="hidden" name={@profile_form[:contact].name} value="false" />
              <input id={@profile_form[:contact].id} type="checkbox" name={@profile_form[:contact].name}
                value="true" checked={Phoenix.HTML.Form.normalize_value("checkbox", @profile_form[:contact].value)} />
              Acepto recibir mensajes de Ágora por WhatsApp sobre competencias y promociones.
            </label>
          <% else %>
            <input type="hidden" name="profile[existing]" value="true" />
          <% end %>
          <button id="save-profile" class="primary" type="submit" phx-disable-with="Guardando…">Guardar partida</button>
        </fieldset>
        <button id="dismiss-profile" data-dismiss-button class="secondary" phx-click="dismiss_profile" type="button">Ahora no</button>
      </.form>
    </dialog>
    <dialog :if={@score_dialog?} id="score-dialog" class="game-dialog" phx-hook="GameDialog" data-dismiss="dismiss_score"
      aria-labelledby="score-title">
      <h2 id="score-title">Publica tu puntaje</h2>
      <p>El nombre que elijas aparecerá junto a tus {@game.score} puntos en la clasificación pública.</p>
      <p :if={@score_error} id="score-error" role="alert">{@score_error}</p>
      <p id="score-offline" data-offline role="status" hidden>Se perdió la conexión. Podrás publicar cuando vuelva.</p>
      <.form for={@score_form} id="publish-score-form" phx-submit="publish_score">
        <fieldset data-fields>
          <.profile_input field={@score_form[:public_name]} label="Nombre público" type="text" autocomplete="off" />
          <button id="publish-score" class="primary" type="submit" phx-disable-with="Publicando…">Publicar</button>
        </fieldset>
        <button id="dismiss-score" data-dismiss-button class="secondary" phx-click="dismiss_score" type="button">Cancelar</button>
      </.form>
    </dialog>
    </Layouts.app>
    """
  end

  attr(:field, Phoenix.HTML.FormField, required: true)
  attr(:label, :string, required: true)
  attr(:type, :string, required: true)
  attr(:autocomplete, :string, required: true)

  defp profile_input(assigns) do
    ~H"""
    <label for={@field.id}>{@label}</label>
    <input id={@field.id} name={@field.name} type={@type} autocomplete={@autocomplete}
      value={@field.value} required aria-invalid={to_string(@field.errors != [])} aria-describedby={"#{@field.id}-errors"} />
    <div id={"#{@field.id}-errors"} aria-live="polite">
      <p :for={{message, _opts} <- @field.errors}>{message}</p>
    </div>
    """
  end

  defp icon(%{name: "board-speaker"} = assigns) do
    ~H"""
    <svg class="board-sound-icon" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
      <path d="M1 6h3l4-4v12l-4-4H1z" />
      <path class="board-sound-waves" d="M10 6h2v4h-2zM12 3h2v2h-2zM14 5h2v6h-2zM12 11h2v2h-2z" />
      <path class="board-sound-cross" d="M10 5h2v2h-2zM14 5h2v2h-2zM12 7h2v2h-2zM10 9h2v2h-2zM14 9h2v2h-2z" />
    </svg>
    """
  end

  defp score_form, do: %PublishedScore{} |> PublishedScore.changeset(%{}) |> to_form()

  defp phone_digits("+52" <> phone), do: phone
  defp phone_digits(phone) when is_binary(phone), do: phone
  defp phone_digits(_), do: ""

  defp publishable?(%{game: %{mode: :solo, over: true, saved: true}, published?: false}), do: true
  defp publishable?(_), do: false

  defp update_game(socket, state) do
    if socket.assigns.game && socket.assigns.game.game_id == state.game_id do
      assign(socket, :game, state)
    else
      socket |> assign(game: state, score_dialog?: false) |> refresh_publication(state)
    end
  end

  defp refresh_publication(socket, %{mode: :solo, over: true, game_id: id}) when is_binary(id) do
    case Games.published_score?(id) do
      {:ok, published?} ->
        assign(socket,
          published?: published?,
          score_dialog?: socket.assigns.score_dialog? and not published?
        )

      {:error, _} ->
        socket
    end
  end

  defp refresh_publication(socket, _), do: assign(socket, :published?, false)

  defp profile_form(attrs \\ %{"phone" => "+52"}, action \\ nil) do
    %Profile{} |> Profile.changeset(attrs) |> to_form(action: action)
  end

  defp refresh_profile(socket) do
    token = socket.assigns.player_token

    case {Games.profile(token), Games.contact_allowed?(token)} do
      {{:ok, profile}, {:ok, allowed}} ->
        assign(socket, profile_registered?: not is_nil(profile), contact_allowed?: allowed)

      _ ->
        socket
    end
  end

  defp confirm_save(socket) do
    assign(socket,
      profile_dialog?: false,
      profile_form: profile_form(),
      profile_error: nil,
      notice: "Partida guardada."
    )
  end

  defp prompt_eligible?(%{game: %{moves: moves} = game} = assigns),
    do:
      moves > 0 and not assigns.profile_dismissed? and not assigns.profile_dialog? and
        (not game.saved or not assigns.profile_registered?)

  defp prompt_eligible?(_), do: false

  defp maybe_prompt(socket, true) do
    if connected?(socket) and prompt_eligible?(socket.assigns),
      do: open_profile(socket),
      else: socket
  end

  defp maybe_prompt(socket, false), do: socket

  defp open_profile(%{assigns: %{game: %{moves: moves}}} = socket) when moves > 0,
    do: assign(socket, profile_dialog?: true)

  defp open_profile(socket), do: socket

  defp sprite(level, special) do
    {basename, _name} = Map.fetch!(@sprite_names, level)
    suffix = if special, do: "-fusion", else: ""
    "/assets/sprites/#{basename}#{suffix}-64.png"
  end

  defp tile_name(level) do
    {_basename, name} = Map.fetch!(@sprite_names, level)
    name
  end

  defp cell_label(index, 0, _special),
    do: "Fila #{div(index, 6) + 1}, columna #{rem(index, 6) + 1}: casilla vacía"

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
