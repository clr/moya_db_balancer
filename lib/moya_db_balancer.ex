defmodule MoyaDbBalancer do
  @moduledoc """
  Utility functions for selecting and calling connected moya_db nodes.
  """

  alias MoyaDbBalancer.NodeSelector

  @rpc_timeout 10_000

  @spec call_remote(map()) :: {:ok, map()} | {:error, term()}
  def call_remote(request) do
    with {:ok, node} <- NodeSelector.next_node(),
         response <- :erpc.call(node, MoyaDB.API, :handle_request, [request], @rpc_timeout) do
      MoyaDbBalancer.Metrics.record_outbound(Atom.to_string(node))
      normalize_response(response)
    else
      {:error, _reason} = error -> error
      {:erpc, reason} -> {:error, {:erpc, reason}}
      other -> {:error, {:unexpected_response, other}}
    end
  rescue
    error ->
      {:error, {:erpc_error, error}}
  catch
    :exit, reason ->
      {:error, {:erpc_exit, reason}}
  end

  defp normalize_response(%{status: status, body: body} = response) when is_integer(status) do
    headers = normalize_headers(Map.get(response, :headers, []))
    {:ok, %{status: status, headers: headers, body: body}}
  end

  defp normalize_response(other), do: {:error, {:invalid_proxy_response, other}}

  defp normalize_headers(headers) when is_list(headers) do
    Enum.flat_map(headers, fn
      {k, v} when is_binary(k) and is_binary(v) -> [{String.downcase(k), v}]
      {k, v} when is_list(k) and is_list(v) -> [{String.downcase(to_string(k)), to_string(v)}]
      _ -> []
    end)
  end

  defp normalize_headers(_), do: []

  @spec connected_moya_db_nodes() :: [node()]
  def connected_moya_db_nodes do
    [Node.self() | Node.list()]
    |> Enum.uniq()
    |> Enum.reject(&(&1 == Node.self()))
    |> Enum.filter(fn node -> String.contains?(Atom.to_string(node), "moya_db") end)
  end
end
