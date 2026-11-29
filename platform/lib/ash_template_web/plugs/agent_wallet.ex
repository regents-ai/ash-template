defmodule AshTemplateWeb.Plugs.AgentWallet do
  @moduledoc """
  Signs in an agent from its signed request. The agent signs in once
  (`regents auth login --site ash-template`, or its own SIWA signer) and
  signs every request after that over its exact method, path and body. The service
  checks the signature and the sign-in (`Siwa.AgentAuthPlug`), so only a wallet
  it vouches for becomes the actor, as itself (`AshTemplate.Actors.Agent`).
  Cookies grant nothing here. Whether a paired agent still acts for its person
  (`AshTemplate.Agents.ForPerson`) is checked again just before the answer
  leaves, so a change during the request never sends the person's data. Every
  refusal answers
  `{"error": {"code", "message", "hint"}}`, with the service's own words when it
  refused.

  Once the signature and the pairing are checked, an agent acting for its person
  spends that person's budget: 120 requests a minute for all the agents paired
  with them, after the endpoint's 120 for each address, answered past it as the
  endpoint answers its own (`RegentAgentAccess.RateLimit`). An agent acting as
  itself has no person, and keeps only its address's. The hosted MCP server checks
  the same signature with hooks of its own (`AshTemplateWeb.Plugs.McpAgent`) and
  never spends this budget, so an agent busy on one never uses up the other.
  """

  @behaviour Plug
  @behaviour Siwa.AgentAuthPlug.Hooks

  import Plug.Conn

  require Logger

  alias AshTemplate.Accounts.RequestRateLimiter
  alias AshTemplate.Actors.{Agent, System}
  alias AshTemplate.Agents
  alias AshTemplate.Agents.ForPerson
  alias RegentAgentAccess.RateLimit
  alias RegentHttp.UnexpectedFailure

  @hint "Sign in with regents auth login --site ash-template (how: https://template.regents.sh/agents.md), then send the request again."

  # What an agent that is not acting as its person is told, the same at every door.
  @not_person %{
    "agent_not_paired" =>
      {403, "This agent is not paired with an account.",
       "Ask your person to sign in on this site and pair you with Pair New Agent on their Agents page, then send the request again. Help: https://regents.sh/patchbay/errors/agent_not_paired"},
    "person_not_here" =>
      {403, "The person this agent is paired with hasn't signed in on this site yet.",
       "Ask your person to sign in on this site once, then send the request again. Help: https://regents.sh/patchbay/errors/person_not_here"}
  }
  @unavailable %{
    code: "unavailable",
    message: "The paired account could not be read.",
    hint: "Try again in a moment."
  }

  # Refusals made here or by the shared plug, before or after the sign-in service
  # answered.
  @refusals %{
    duplicate_proof: {401, "A signature header was sent more than once.", @hint},
    unsupported_query: {401, "A signed request here takes no query string.", @hint},
    missing_signed_body:
      {401, "Send the body as JSON, signed with the rest of the request.", @hint},
    unsupported_principal: {401, "Only a wallet signed in to this site can do this.", @hint},
    siwa_request_failed:
      {503, "The sign-in service could not be reached.", "Try again in a moment."},
    agent_unavailable:
      {503, "The agent could not be signed in right now.", "Try again in a moment."}
  }

  @budget RateLimit.init(
            policy: "agent",
            limit: 120,
            window: 60,
            admit: &RequestRateLimiter.admit/3,
            key: &__MODULE__.person/1
          )

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts),
    do: conn |> Siwa.AgentAuthPlug.call(siwa_options(__MODULE__)) |> spend()

  # Only an agent acting for its person spends, and only once both are checked.
  defp spend(%{halted: false, assigns: %{actor: %Agent{pairing: :active}}} = conn),
    do: RateLimit.call(conn, @budget)

  defp spend(conn), do: conn

  @doc false
  def person(conn), do: conn.assigns.actor.privy_user_id

  @doc """
  The shared plug's options, with `hooks` signing in and refusing: this module,
  or a door that answers in its own shape with `verified_actor/2` and
  `refusal/1` (`AshTemplateWeb.Plugs.McpAgent`).
  """
  @spec siwa_options(module()) :: keyword()
  def siwa_options(hooks),
    do: [client: RegentAgents.Broker, hooks: hooks, audience: RegentAgents.Broker.audience()]

  # The shared plug has already refused a query string and a body it did not
  # capture whole. A body sent here is JSON.
  @impl Siwa.AgentAuthPlug.Hooks
  def before_verify(conn, _headers) do
    if is_map_key(conn.assigns, :raw_body) and not json?(conn),
      do: refused(:missing_signed_body),
      else: {:ok, nil}
  end

  # The hello card the agent shows beside its signed request, once it passes for
  # this wallet, is `conn.assigns.hello_card`, else nil (`RegentAgents.HelloCard`).
  @impl Siwa.AgentAuthPlug.Hooks
  def accept(conn, data, _context) do
    with {:ok, actor} <- verified_actor(conn, data) do
      {:ok,
       conn
       |> assign(:actor, actor)
       |> recheck_before_send(actor)
       |> RegentAgents.HelloCard.put_card(actor.wallet_address)}
    end
  end

  @doc """
  The actor the wallet the sign-in service verified (`data`, its answer) signs
  in as, or the refusal `deny/2` takes when it can't.
  """
  @spec verified_actor(Plug.Conn.t(), map()) :: {:ok, Agent.t()} | {:error, map()}
  def verified_actor(
        conn,
        %{
          "verified" => true,
          "walletAddress" => address,
          "agentBook" => book,
          "principal" => %{
            "kind" => "wallet",
            "wallet_address" => address,
            "chain_id" => 8453,
            "audience" => audience
          }
        }
      ) do
    if audience == RegentAgents.Broker.audience(),
      do: sign_in(conn, address, book),
      else: refused(:unsupported_principal)
  end

  def verified_actor(_conn, _data), do: refused(:unsupported_principal)

  defp sign_in(conn, address, book) do
    with {:error, error} <- actor_for(address, book) do
      UnexpectedFailure.log(conn, error)
      refused(:agent_unavailable)
    end
  end

  @doc """
  The actor a wallet the sign-in service vouches for acts as here: the agent as
  itself, or acting for its person while it may (`ForPerson.resolve/1`). `book`
  is the service's World ID reading, or nil. The hosted MCP server uses it too,
  for the wallet of a connected app's own identity
  (`AshTemplateWeb.Plugs.McpAgent`).
  """
  @spec actor_for(String.t(), map() | nil) :: {:ok, Agent.t()} | {:error, term()}
  def actor_for(address, book \\ nil) do
    with {:ok, agent} <- Agents.sign_in_agent(address, actor: %System{}) do
      agent = with_backing(agent, book)

      case ForPerson.resolve(agent.wallet_address) do
        {:ok, pairing, account} -> for_person(agent, account, pairing)
        {:error, :not_paired} -> {:ok, Agent.for_agent(agent)}
        {:error, :person_not_here} -> {:ok, Agent.for_agent(agent, :person_not_here)}
        {:error, error} -> {:error, error}
      end
    end
  end

  defp for_person(agent, account, pairing) do
    app_id = :ash_template |> Application.fetch_env!(:privy) |> Keyword.fetch!(:app_id)

    with {:ok, profile_id} <- RegentIdentity.profile_id(app_id, pairing.privy_user_id),
         do: {:ok, Agent.paired(agent, account, pairing, profile_id)}
  end

  @doc """
  Checks again, just before the answer leaves, that a paired agent still acts
  for its person, and replaces the answer when it no longer does: with
  `replace`, given the conn, the refusal's status and its
  `{code, message, hint}`, or in this site's `{"error": ...}` shape.
  """
  @spec recheck_before_send(
          Plug.Conn.t(),
          Agent.t(),
          (Plug.Conn.t(), pos_integer(), map() -> Plug.Conn.t())
        ) :: Plug.Conn.t()
  def recheck_before_send(conn, actor, replace \\ &replace/3)

  def recheck_before_send(conn, %Agent{pairing: :active} = actor, replace),
    do: register_before_send(conn, &recheck(&1, actor, replace))

  def recheck_before_send(conn, _actor, _replace), do: conn

  # The request ran after the agent was read as acting for its person. Before
  # anything is sent it must still act for that person under that pairing
  # (`ForPerson.still/1`); otherwise the answer is replaced, so an unpairing, a
  # new pairing or the person's sign-in with no wallet during the request never
  # sends the person's data.
  defp recheck(conn, %Agent{} = actor, replace) do
    case ForPerson.still(actor) do
      :ok ->
        conn

      {:error, :not_paired} ->
        not_person(conn, "agent_not_paired", replace)

      {:error, :person_not_here} ->
        not_person(conn, "person_not_here", replace)

      {:error, error} when conn.status in 200..299 ->
        conn |> UnexpectedFailure.log(error) |> replace.(503, @unavailable)

      {:error, _error} ->
        conn
    end
  end

  defp not_person(conn, code, replace) do
    {status, message, hint} = Map.fetch!(@not_person, code)
    replace.(conn, status, %{code: code, message: message, hint: hint})
  end

  defp replace(conn, status, body) do
    %{conn | status: status, resp_body: Jason.encode_to_iodata!(%{error: body})}
    |> put_resp_content_type("application/json")
  end

  @doc """
  The `{status, message, hint}` of each refusal `not_person_code/1` names, for a
  door's own table of refusals.
  """
  def not_person_refusals, do: @not_person

  @doc """
  The refusal code for an agent that acts as itself where only an agent acting as
  its person may go, naming what it is missing.
  """
  def not_person_code(%Agent{pairing: :none}), do: "agent_not_paired"
  def not_person_code(%Agent{pairing: :person_not_here}), do: "person_not_here"

  # The person World ID says stands behind the wallet, once the wallet has accepted
  # them. Null names nobody and changes nothing: the link, once made, stays.
  #
  # Nothing here decides what the agent may do, so a save that fails never fails
  # the request: the agent goes on as it was read, and its next request saves the
  # same thing.
  defp with_backing(agent, %{"humanId" => human_id, "agentCount" => count}) do
    case Agents.record_backing(agent, human_id, count, actor: %System{}) do
      {:ok, agent} ->
        agent

      # Logged by the agent's id and the kind of failure alone: the wallet address
      # beside a World ID person would tie the two together in the log, and the
      # failure's words can hold the person's number.
      {:error, error} ->
        Logger.warning(
          "Saving the World ID person of agent #{agent.id} failed: #{inspect(failure_kinds(error))}"
        )

        agent
    end
  end

  defp with_backing(agent, nil), do: agent

  defp failure_kinds(%{errors: [_ | _] = errors}), do: Enum.map(errors, & &1.__struct__)
  defp failure_kinds(error), do: [error.__struct__]

  @impl Siwa.AgentAuthPlug.Hooks
  def deny(conn, failure) do
    {status, error} = refusal(failure)

    conn
    |> put_status(status)
    |> Phoenix.Controller.json(%{error: error})
    |> halt()
  end

  @doc """
  The status and `{code, message, hint}` of a refused sign-in (`deny/2`'s
  `failure`), made here or by the shared plug, or the sign-in service's status
  and its own words.
  """
  @spec refusal(map()) :: {pos_integer(), map()}
  def refusal(%{reason: reason}) when is_map_key(@refusals, reason) do
    {status, message, hint} = Map.fetch!(@refusals, reason)
    {status, %{code: to_string(reason), message: message, hint: hint}}
  end

  def refusal(%{siwa_status: status} = failure) do
    {status,
     %{
       code: failure[:siwa_code] || "sign_in_refused",
       message: failure[:siwa_message] || "The request's wallet signature was not accepted.",
       hint: failure[:siwa_hint] || @hint
     }}
  end

  defp json?(conn) do
    case get_req_header(conn, "content-type") do
      [type] -> type |> String.split(";", parts: 2) |> hd() |> String.trim() == "application/json"
      _other -> false
    end
  end

  defp refused(reason), do: {:error, %{reason: reason, source: :agent_wallet}}
end
