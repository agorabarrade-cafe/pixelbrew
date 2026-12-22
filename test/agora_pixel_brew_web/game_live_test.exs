defmodule AgoraPixelBrewWeb.GameLiveTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  alias AgoraPixelBrew.Games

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

  test "solo sends one sound for a confirmed move and stays silent on load, rejection and reset" do
    {:ok, view, _html} = live(build_conn(), "/")
    assert has_element?(view, "#board-sound[aria-pressed='true']")
    refute_push_event(view, "board-sound", _)

    render_click(element(view, "#cell-0"))
    assert_push_event(view, "board-sound", %{effect: :place})
    assert has_element?(view, "#cell-0.filled")

    render_hook(view, "place", %{"index" => "0"})
    assert has_element?(view, "#game-message", "Esa casilla está ocupada.")
    refute_push_event(view, "board-sound", _)

    render_click(element(view, "#restart-game"))
    assert has_element?(view, "#cell-0:not(.filled)")
    refute_push_event(view, "board-sound", _)
  end

  test "both cooperative players receive one sound for the same confirmed move" do
    assert {:ok, code} = Games.create_room("sound-host")
    path = "/s/#{code}"

    {:ok, host, _html} =
      live(init_test_session(build_conn(), player_token: "sound-host"), path)

    {:ok, guest, _html} =
      live(init_test_session(build_conn(), player_token: "sound-guest"), path)

    assert has_element?(host, "#cell-0:not([disabled])")
    render_click(element(host, "#cell-0"))

    assert_push_event(host, "board-sound", %{effect: :place})
    assert_push_event(guest, "board-sound", %{effect: :place})
    assert has_element?(guest, "#cell-0.filled")
    refute_push_event(host, "board-sound", _)
    refute_push_event(guest, "board-sound", _)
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

    render_submit(form(view, "#save-profile-form", profile: %{name: "Ana", phone: "123"}))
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
