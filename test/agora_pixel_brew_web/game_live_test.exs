defmodule AgoraPixelBrewWeb.GameLiveTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  @endpoint AgoraPixelBrewWeb.Endpoint

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(AgoraPixelBrew.Repo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    :ok
  end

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

  test "guest dismisses the prompt and can reopen it, validate, save, and revoke consent" do
    {:ok, view, _} = live(build_conn(), "/")
    refute has_element?(view, "#open-profile")

    render_click(element(view, "#cell-0"))
    assert has_element?(view, "#open-profile")
    render_hook(view, "profile_timer")
    assert has_element?(view, "#profile-dialog")
    render_click(element(view, "#dismiss-profile"))
    render_hook(view, "profile_reconnect")
    refute has_element?(view, "#profile-dialog")
    render_click(element(view, "#open-profile"))
    assert has_element?(view, ".phone-input > span", "+52")
    assert has_element?(view, "#profile_phone[inputmode='numeric']")
    assert has_element?(view, "#profile_phone[value='']")

    render_change(form(view, "#save-profile-form", profile: %{name: "Ana", phone: "123"}))
    assert has_element?(view, "#profile_phone[aria-invalid='true']")
    refute has_element?(view, "#profile_contact[checked]")

    render_submit(
      form(view, "#save-profile-form",
        profile: %{name: "Ana", phone: "5555550101", contact: "true"}
      )
    )

    refute has_element?(view, "#profile-dialog")
    assert has_element?(view, "#game-message", "Partida guardada.")
    assert has_element?(view, "#revoke-contact")
    render_click(element(view, "#revoke-contact"))
    refute has_element?(view, "#revoke-contact")
  end
end
