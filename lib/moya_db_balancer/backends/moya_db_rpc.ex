defmodule MoyaDbBalancer.Backends.MoyaDbRpc do
  @moduledoc """
  Backend adapter that forwards requests to `moya_db` nodes via distributed Erlang RPC.
  """

  @behaviour MoyaDbBalancer.Backends.Adapter

  alias MoyaDbBalancer.NodeSelector

  @rpc_timeout 10_000

  @impl true
  def handle_request(request) do
    {module, function} = remote_handler()

    with {:ok, node} <- NodeSelector.next_node(),
         response <- :erpc.call(node, module, function, [request], @rpc_timeout) do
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

  defp remote_handler do
    case Application.get_env(:moya_db_balancer, :remote_handler, {MoyaDB.API, :handle_request}) do
      {module, function} when is_atom(module) and is_atom(function) -> {module, function}
      other -> raise ArgumentError, "invalid :remote_handler config: #{inspect(other)}"
    end
  end
end
