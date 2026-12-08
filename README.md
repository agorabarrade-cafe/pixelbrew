# Ágora Pixel Brew — MVP Phoenix LiveView

Juego de fusión **6×6** en pixel art, para **1 jugador** o **2 jugadores conectados desde teléfonos distintos**. Esta versión sustituye al backend Python y al frontend JavaScript del prototipo anterior: la interfaz y las acciones se realizan con **Phoenix LiveView**. No hay Phoenix Channels propios ni WebSockets programados manualmente.

## Características

- 7 niveles de café: grano → cafeto → costal → molino → máquina espresso → Brew Bar → sucursal Ágora.
- **Fusionar exactamente 3** piezas iguales adyacentes (arriba, abajo, izquierda, derecha) produce el siguiente nivel **normal**.
- **Fusionar 4 o más** produce el siguiente nivel **especial** (sprite alternativo de color, **sin marco dorado**).
- Fusiones encadenadas, puntuación, siguiente pieza, reinicio, fin de partida.
- Un solo tablero sincronizado para dos jugadores, turnos alternados, pausa cuando falta uno de los dos y recuperación tras reconexión.
- Salas con código de seis caracteres, enlace de invitación y una identidad por navegador guardada en cookie firmada.
- Cada partida vive en un `GenServer` bajo `DynamicSupervisor`; `Phoenix.PubSub` notifica a las vistas.
- PostgreSQL usa un volumen persistente al ejecutar Docker Compose.

## Inicio rápido con Docker

Requisitos: Docker + Docker Compose y acceso a Internet durante la **primera compilación** para descargar las dependencias Hex.

```sh
docker compose up --build
```

Abre **http://localhost:4000** en el ordenador donde corre Docker.

## Inicio rápido sin Docker

Requisitos: Erlang/OTP compatible con Elixir **1.18 o superior**, Elixir, Hex y `mix`.

```sh
mix local.hex --force
mix deps.get
mix assets.vendor
mix ecto.setup
mix compile
mix phx.server
```

Abre **http://localhost:4000**. La tarea `mix assets.vendor` reúne Phoenix, LiveView y los hooks de la aplicación en `priv/static/assets/app.js`; no usa CDN.

Configura `DATABASE_URL` para PostgreSQL local y `TEST_DATABASE_URL` para una base separada de pruebas. El Dockerfile compila para producción por defecto. Configura también `PHX_HOST` y `PHX_HTTPS=true` si usas un proxy HTTPS. En producción, confirma la disponibilidad de PostgreSQL y prueba la restauración de un respaldo antes de migrar. Conserva `SECRET_KEY_BASE` entre despliegues para mantener las sesiones firmadas. La cookie del jugador se conserva hasta un año en el navegador original.

`PROFILE_PROMPT_MS` permite ajustar el intervalo de invitación al guardado. El valor predeterminado es de dos minutos.

## Probar con dos teléfonos

1. Ambos teléfonos deben acceder a la **misma instancia**. En una misma Wi‑Fi, identifica la IP LAN del equipo que ejecuta Docker y abre `http://IP_LAN:4000` desde cada teléfono (asegura que el firewall permita el puerto 4000).
2. En el teléfono 1, toca **DOS JUGADORES → CREAR SALA PRIVADA**.
3. Comparte el enlace generado con el teléfono 2 o dicta el código de seis caracteres.
4. El teléfono 2 abre el enlace en otro navegador/dispositivo; se registra como jugador 2 y la partida se activa.
5. Colocan piezas por turnos. Si uno desconecta, la partida queda pausada hasta su regreso en el mismo navegador, con la misma cookie de sesión.

**Si están en ciudades o redes distintas**, despliega el contenedor en un servidor público con dominio, HTTPS y WebSockets habilitados en el proxy inverso. No hay URL pública desplegada en este ZIP.

## Pruebas

```sh
mix test
```

ExUnit cubre las reglas del motor, los turnos, el guardado y la reanudación, el consentimiento y la clasificación.

## Estructura

```
lib/agora_pixel_brew/games/engine.ex   # reglas puras
lib/agora_pixel_brew/games/room.ex     # GenServer de una partida
lib/agora_pixel_brew/games.ex          # contexto y supervisor dinámico
lib/agora_pixel_brew_web/live/game_live.ex  # interfaz HEEx + eventos
lib/agora_pixel_brew_web/router.ex     # rutas / y /s/:code
priv/static/assets/sprites/           # sprites originales de la v1.4
priv/static/assets/style.css          # interfaz adaptable móvil
assets/js/app.js                       # hooks JavaScript de LiveView
```

**Nota de marca:** el rótulo Ágora ilustrado sigue siendo una versión provisional, no el logotipo oficial reproducido desde un original.

## Limitaciones de MVP

- Las partidas invitadas se mantienen en memoria hasta que se guardan. Cada sala activa se coordina en un único nodo BEAM.
- Una sala no elimina jugadores inactivos automáticamente: los dos lugares quedan reservados para sus navegadores. No hay invitaciones con caducidad ni inicio de sesión de usuario.
- Reiniciar la partida está permitido a cualquiera de los dos participantes; para un producto público conviene agregar confirmación de ambos.
- Se conservan las reglas de la versión 1.4. Los complementos coleccionables son decorativos y no activan poderes.
