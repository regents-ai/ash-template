defmodule AshTemplate.Rooms.Like do
  @moduledoc """
  One signed-in person liking one room message (`AshTemplate.Rooms.Message`),
  once: liking it again changes nothing, and only they can take it back. An
  agent they paired likes for them. Everyone sees how many likes a message has
  (its `like_count`); who liked it stays with each person. A like and a like
  taken back move that count in their own transaction (`CountLike`), and the
  message publishes the count it moved to, so no open page reads it again.

  Liking and taking back share one allowance for each person and one for each
  client address (`AshTemplate.Limits.LimitWrites`): far more than anyone liking
  their way through a room, far fewer than a script toggling a like many times a
  second, which every open page of the room would hear.
  """

  use Ash.Resource,
    domain: AshTemplate.Rooms,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [Ash.Notifier.PubSub]

  alias AshTemplate.Accounts.HumanAccount
  alias AshTemplate.Limits.LimitWrites
  alias AshTemplate.Rooms
  alias AshTemplate.Rooms.Like.CountLike
  alias AshTemplate.Rooms.Message

  postgres do
    table "room_message_likes"
    repo(AshTemplate.Repo)

    references do
      reference(:message, on_delete: :delete)
    end
  end

  attributes do
    uuid_primary_key :id
    # The liked message's room, as the message has it.
    attribute :room, :string, allow_nil?: false
    create_timestamp :inserted_at
  end

  relationships do
    belongs_to :message, Message, allow_nil?: false

    belongs_to :liker, HumanAccount do
      allow_nil? false
      attribute_type :integer
    end
  end

  identities do
    identity :one_per_liker, [:message_id, :liker_id]
  end

  actions do
    defaults [:read]

    # The like the actor gave this message, if they gave one.
    read :mine do
      get? true
      argument :message_id, :uuid, allow_nil?: false
      filter expr(message_id == ^arg(:message_id) and liker_id == ^actor(:human_account_id))
    end

    create :like do
      accept [:message_id]
      upsert? true
      upsert_identity :one_per_liker
      upsert_fields []
      upsert_condition expr(false)
      return_skipped_upsert? true
      change {RegentAgents.RequirePairing, repo: AshTemplate.Repo}
      change set_attribute(:liker_id, actor(:human_account_id))

      change {LimitWrites, allowance: :like, address_allowance: :like_address, field: :message_id}

      # Filed under the room of the message named, while that message is still
      # here. Locked FOR SHARE inside the transaction so a concurrent delete
      # cannot race past this check under PostgreSQL READ COMMITTED.
      change fn changeset, context ->
        Ash.Changeset.before_action(changeset, fn changeset ->
          message_id = Ash.Changeset.get_attribute(changeset, :message_id)
          opts = Keyword.put(Ash.Context.to_opts(context), :query, lock: "FOR SHARE")

          case Rooms.get_message(message_id, opts) do
            {:ok, %Message{room: room}} ->
              Ash.Changeset.force_change_attribute(changeset, :room, room)

            _gone ->
              Ash.Changeset.add_error(changeset,
                field: :message_id,
                message: "That message is no longer here."
              )
          end
        end)
      end

      change {CountLike, by: 1}
    end

    # The allowance is spent before the transaction opens, so a take-back is not
    # a single atomic statement.
    destroy :destroy do
      primary? true
      require_atomic? false
      change {RegentAgents.RequirePairing, repo: AshTemplate.Repo}
      change {LimitWrites, allowance: :like, address_allowance: :like_address, field: :message_id}
      change {CountLike, by: -1}
    end
  end

  policies do
    policy always() do
      authorize_if actor_attribute_equals(:role, :human)
      authorize_if {RegentAgents.Checks.Paired, repo: AshTemplate.Repo}
    end

    policy action_type([:read, :destroy]) do
      authorize_if expr(liker_id == ^actor(:human_account_id))
    end
  end

  # Private per-account like state delta so a person's LiveView stays in sync
  # with their paired agent's likes without leaking who liked on the public room topic.
  pub_sub do
    module Phoenix.PubSub
    name AshTemplate.PubSub
    prefix "likes"
    broadcast_type :broadcast

    publish :like, [:liker_id],
      filter: &(!Ash.Resource.get_metadata(&1.data, :upsert_skipped)),
      transform: &%{room: &1.data.room, message_id: &1.data.message_id, liked: true}

    publish :destroy, [:liker_id],
      transform: &%{room: &1.data.room, message_id: &1.data.message_id, liked: false}
  end

  @doc "The private topic every like and take-back by `human_account_id` is published on."
  def topic(human_account_id), do: "likes:#{human_account_id}"
end
