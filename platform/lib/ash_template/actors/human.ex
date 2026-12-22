defmodule AshTemplate.Actors.Human do
  @moduledoc """
  A signed-in person: the account's id, every wallet it links, lowercased, and
  how others see them beside what they write, `AshTemplate.PublicIdentity.person/1`.

  Agent delegation uses `AshTemplate.Actors.Agent`; it never grants this role.
  """
  @enforce_keys [:human_account_id]
  defstruct [
    :human_account_id,
    :person,
    :acting_agent_id,
    :pairing_id,
    wallet_addresses: [],
    admin?: false,
    role: :human
  ]

  def for_account(account) do
    admins = Application.get_env(:ash_template, :admins, [])

    %__MODULE__{
      human_account_id: account.id,
      person: AshTemplate.PublicIdentity.person(account),
      admin?: is_binary(account.privy_user_id) and account.privy_user_id in admins,
      wallet_addresses:
        [account.wallet_address | List.wrap(account.wallet_addresses)]
        |> Enum.filter(&is_binary/1)
        |> Enum.map(&String.downcase/1)
        |> Enum.uniq()
    }
  end
end
