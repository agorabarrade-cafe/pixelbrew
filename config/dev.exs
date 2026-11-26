import Config
config :phoenix, :stacktrace_depth, 20
# Permite abrir el prototipo desde otros teléfonos por una IP LAN variable.
# En producción NO desactivar la comprobación de Origin; configura PHX_HOST.
config :agora_pixel_brew, AgoraPixelBrewWeb.Endpoint,
  debug_errors: true,
  code_reloader: false,
  check_origin: false
