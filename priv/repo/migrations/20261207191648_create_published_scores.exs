defmodule AgoraPixelBrew.Repo.Migrations.CreatePublishedScores do
  use Ecto.Migration

  def change do
    create table(:published_scores, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:game_id, references(:saved_games, type: :uuid), null: false)
      add(:public_name, :string, null: false)
      add(:score, :bigint, null: false)
      add(:published_at, :utc_datetime_usec, null: false)
    end

    create(unique_index(:published_scores, [:game_id]))
    create(constraint(:published_scores, :nonnegative_score, check: "score >= 0"))
  end
end
