defmodule MoyaDbBalancer do
  @moduledoc """
  Utility functions for dispatching proxy requests to configured backends.
  """

  @type proxy_request :: %{
          method: binary(),
          path: binary(),
          query: binary(),
          headers: [{binary(), binary()}],
          raw_body: binary()
        }

  @type proxy_response :: %{
          status: integer(),
          headers: [{binary(), binary()}],
          body: term()
        }

  @spec dispatch(proxy_request()) :: {:ok, proxy_response()} | {:error, term()}
  def dispatch(request) do
    backend().handle_request(request)
  end

  defp backend do
    case Application.get_env(:moya_db_balancer, :backend, MoyaDbBalancer.Backends.MoyaDbRpc) do
      module when is_atom(module) -> module
      other -> raise ArgumentError, "invalid :backend config: #{inspect(other)}"
    end
  end

  @spec connected_moya_db_nodes() :: [node()]
  def connected_moya_db_nodes do
    configured_hosts =
      :moya_db_balancer
      |> Application.get_env(:cluster_hosts, [])
      |> MapSet.new()

    [Node.self() | Node.list()]
    |> Enum.uniq()
    |> Enum.reject(&(&1 == Node.self()))
    |> Enum.filter(&MapSet.member?(configured_hosts, &1))
  end
end
