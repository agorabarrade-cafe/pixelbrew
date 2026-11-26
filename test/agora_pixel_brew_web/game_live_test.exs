defmodule AgoraPixelBrewWeb.GameLiveTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  @endpoint AgoraPixelBrewWeb.Endpoint

  test "home displays the six-by-six live board and normal/special fusion rules" do
    {:ok, view, html} = live(build_conn(), "/")
    assert html =~ "ÁGORA"
    assert html =~ "3 piezas exactas"
    assert html =~ "4 o más"
    assert render(view) =~ "cell-35"
    assert render_click(element(view, "#cell-0")) =~ "PUNTUACIÓN"
  end

  test "room creation controls appear in the lobby" do
    {:ok, view, _html} = live(build_conn(), "/")
    render_click(element(view, "button[phx-click='toggle_rooms']"))
    assert has_element?(view, "button[phx-click='create_room']")
    assert has_element?(view, "form[phx-submit='join_room']")
  end
end
