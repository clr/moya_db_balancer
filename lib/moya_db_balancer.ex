defmodule MoyaDbBalancer do
  @moduledoc """
  Utility functions for selecting and calling connected moya_db nodes.
  """

  alias MoyaDbBalancer.NodeSelector

  @spec call_remote(map()) :: {:ok, map()} | {:error, term()}
  def call_remote(request) do
    with {:ok, node} <- NodeSelector.next_node(),
         {module, function} <- Application.fetch_env!(:moya_db_balancer, :remote_handler),
         response <- :rpc.call(node, module, function, [request], 10_000) do
      normalize_response(response)
    else
      {:error, _reason} = error -> error
      {:badrpc, reason} -> {:error, reason}
      other -> {:ok, %{status: 200, body: %{result: other}}}
    end
  end

  defp normalize_response(%{status: status, body: body}) when is_integer(status) do
    {:ok, %{status: status, body: body}}
  end

  defp normalize_response(other), do: {:ok, %{status: 200, body: %{result: other}}}

  @spec connected_moya_db_nodes() :: [node()]
  def connected_moya_db_nodes do
    [Node.self() | Node.list()]
    |> Enum.uniq()
    |> Enum.filter(fn node -> String.contains?(Atom.to_string(node), "moya_db") end)
  end
end
