defmodule AshTemplate.Repo.Migrations.AddWebhookQuarantine do
  @moduledoc """
  Holds inbound webhooks that failed signature verification so rotating a
  provider's signing secret never silently drops real events
  (`AshTemplate.WebhookQuarantine`). Additive only: no existing table changes.
  """

  use Ecto.Migration

  def change do
    create table(:webhook_quarantine, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :source, :text, null: false
      add :body_sha256, :binary, null: false
      add :signature_header, :text, null: false
      add :raw_body, :binary, null: false
      add :reason, :text, null: false
      add :received_at, :timestamptz, null: false, default: fragment("now()")
      add :replayed_at, :timestamptz
    end

    create unique_index(:webhook_quarantine, [:source, :body_sha256])

    create index(:webhook_quarantine, [:source, :received_at],
             where: "replayed_at IS NULL",
             name: :webhook_quarantine_pending_index
           )

    create index(:webhook_quarantine, [:received_at])
  end
end
