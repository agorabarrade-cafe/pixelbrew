defmodule AgoraPixelBrewWeb.LeaderboardLiveTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  alias AgoraPixelBrew.{Games, Repo}
  alias AgoraPixelBrew.Games.{BoardState, Engine, Profile, PublishedScore, SavedGame, Storage}

  @endpoint AgoraPixelBrewWeb.Endpoint

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(Repo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    :ok
  end

  test "publication requires ownership and a finished solo game, and retries reuse its result" do
    unfinished = insert_game("owner", 0, false)
    assert {:error, _} = Games.publish_score("owner", unfinished.id, %{"public_name" => "Coffee"})
    game = insert_game("owner", 123, true)
    assert {:error, _} = Games.publish_score("outsider", game.id, %{"public_name" => "Outsider"})

    assert {:error, %Ecto.Changeset{}} =
             Games.publish_score("owner", game.id, %{"public_name" => ""})

    assert {:ok, score} =
             Games.publish_score("owner", game.id, %{"public_name" => "Coffee", "score" => 9999})

    assert score.score == 123

    assert {:ok, repeated} =
             Games.publish_score("owner", game.id, %{"public_name" => "Different"})

    assert repeated.id == score.id
    assert repeated.public_name == "Coffee"
    assert Repo.aggregate(PublishedScore, :count) == 1
  end

  test "ranking uses the first best result per profile, paginates and exposes public fields only" do
    for n <- 1..22 do
      game = insert_game("player-#{n}", 100, true)
      insert_score(game, "Player #{n}", DateTime.add(~U[2026-01-01 00:00:00Z], n))
    end

    insert_game("player-1", 80, true) |> insert_score("Lower", ~U[2026-01-01 00:00:00Z])

    assert {:ok, %{entries: entries, next?: true}} = Games.leaderboard()
    assert Enum.map(entries, & &1.name) == Enum.map(1..10, &"Player #{&1}")
    assert Enum.all?(entries, &(Enum.sort(Map.keys(&1)) == [:id, :name, :rank, :score]))

    {:ok, view, _} = live(build_conn(), "/clasificacion")
    render_async(view)
    assert has_element?(view, "#scores tr:nth-child(10)", "Player 10")
    refute has_element?(view, "#scores tr:nth-child(11)")
    render_click(element(view, "#all-scores"))
    render_async(view)
    assert has_element?(view, "#next-scores")
    render_click(element(view, "#next-scores"))
    render_async(view)
    assert has_element?(view, "#scores tr:nth-child(1)", "Player 21")
    assert has_element?(view, "#scores tr:nth-child(2)", "Player 22")
    refute has_element?(view, "#next-scores")
  end

  test "public ranking has an empty state" do
    {:ok, view, _} = live(build_conn(), "/clasificacion")
    render_async(view)
    assert has_element?(view, "#scores-empty")
  end

  test "the game asks for a public name and keeps the publication after reset" do
    token = "score-live"
    game = insert_game(token, 123, true)
    conn = Plug.Test.init_test_session(build_conn(), player_token: token)
    {:ok, view, _} = live(conn, "/")
    assert has_element?(view, "#open-score")
    refute Repo.exists?(PublishedScore)

    render_click(element(view, "#open-score"))
    assert has_element?(view, "#publish-score-form")
    render_submit(form(view, "#publish-score-form", published_score: %{public_name: "Coffee"}))
    assert has_element?(view, "#score-published")
    refute has_element?(view, "#publish-score-form")

    render_click(element(view, "#restart-game"))
    refute has_element?(view, "#score-published")
    assert {:ok, true} = Games.published_score?(game.id)
  end

  defp insert_game(token, score, finished?) do
    digest = Storage.digest(token)

    profile =
      Repo.get_by(Profile, session_digest: digest) ||
        Repo.insert!(%Profile{
          name: "Private name",
          phone: "+525555550101",
          session_digest: digest
        })

    game =
      if finished? do
        %Engine{board: List.duplicate(7, 36), score: score, over: true, moves: 36}
      else
        Engine.new()
      end

    # Earlier games from the same profile remain available after a reset.
    import Ecto.Query

    Repo.update_all(from(g in SavedGame, where: g.profile_id == ^profile.id),
      set: [active: false]
    )

    Repo.insert!(%SavedGame{
      mode: :solo,
      profile_id: profile.id,
      seats: [digest],
      format_version: BoardState.version(),
      board_state: BoardState.encode(game)
    })
  end

  defp insert_score(game, name, at) do
    Repo.insert!(%PublishedScore{
      game_id: game.id,
      public_name: name,
      score: game.board_state["score"],
      published_at: %{at | microsecond: {elem(at.microsecond, 0), 6}}
    })
  end
end
