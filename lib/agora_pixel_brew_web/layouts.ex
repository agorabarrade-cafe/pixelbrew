defmodule AgoraPixelBrewWeb.Layouts do
  use Phoenix.Component

  @title "Ágora Pixel Brew"
  @description "Combina piezas de café y construye tu propia Brew Bar. Juega en solitario o comparte el tablero con alguien más."

  def root(assigns) do
    base_url = AgoraPixelBrewWeb.Endpoint.url()

    assigns =
      assign(assigns,
        title: @title,
        description: @description,
        share_url: base_url <> assigns.conn.request_path,
        share_image: base_url <> "/assets/agora-pixel-brew-share.jpg"
      )

    ~H"""
    <!DOCTYPE html>
    <html lang="es-MX">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <meta name="theme-color" content="#20130f" />
        <meta name="description" content={@description} />
        <meta property="og:type" content="website" />
        <meta property="og:locale" content="es_MX" />
        <meta property="og:title" content={@title} />
        <meta property="og:description" content={@description} />
        <meta property="og:url" content={@share_url} />
        <meta property="og:image" content={@share_image} />
        <meta property="og:image:type" content="image/jpeg" />
        <meta property="og:image:width" content="1200" />
        <meta property="og:image:height" content="630" />
        <meta property="og:image:alt" content="Ágora Pixel Brew con una cafetera y un grano de café en pixel art" />
        <title>{@title}</title>
        <link rel="stylesheet" href="/assets/style.css" />
        <script defer src="/assets/vendor/phoenix.min.js"></script>
        <script defer src="/assets/vendor/phoenix_live_view.min.js"></script>
        <script defer src="/assets/app.js"></script>
      </head>
      <body>{@inner_content}</body>
    </html>
    """
  end

  def app(assigns) do
    ~H"""
    <div id="app-layout">{@inner_content}</div>
    """
  end
end
