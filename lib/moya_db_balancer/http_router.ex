defmodule MoyaDbBalancer.HttpRouter do
  @moduledoc """
  HTTP API entrypoint that forwards incoming requests to moya_db nodes.
  """

  use Plug.Router

  alias MoyaDbBalancer.Json

  plug(Plug.Logger)
  plug(:match)
  plug(:dispatch)

  get "/health" do
    payload = %{
      status: "ok",
      node: Atom.to_string(Node.self()),
      connected_nodes:
        MoyaDbBalancer.connected_moya_db_nodes()
        |> Enum.map(&Atom.to_string/1)
    }

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Json.encode!(payload))
  end

  get "/db_balancer/v0.1/metrics" do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Json.encode!(MoyaDbBalancer.Metrics.snapshot()))
  end

  match _ do
    {:ok, raw_body, conn} = read_body(conn)

    MoyaDbBalancer.Metrics.record_inbound()

    request = %{
      method: conn.method,
      path: conn.request_path,
      query: conn.query_string,
      headers: conn.req_headers,
      raw_body: raw_body,
      body: parse_body(raw_body, conn)
    }

    case MoyaDbBalancer.call_remote(request) do
      {:ok, %{status: status, headers: headers, body: body}} ->
        MoyaDbBalancer.Metrics.record_response(status)

        conn
        |> put_resp_headers(headers)
        |> send_resp(status, encode_body(body))

      {:error, :no_nodes_available} ->
        MoyaDbBalancer.Metrics.record_response(503)

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(503, Json.encode!(%{error: "no moya_db nodes are currently connected"}))

      {:error, reason} ->
        MoyaDbBalancer.Metrics.record_response(502)

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(502, Json.encode!(%{error: inspect(reason)}))
    end
  end

  defp parse_body(raw_body, conn) do
    case get_req_header(conn, "content-type") do
      [content_type | _] ->
        if is_binary(raw_body) and String.contains?(content_type, "application/json") do
          case Jason.decode(raw_body) do
            {:ok, decoded} -> decoded
            _ -> raw_body
          end
        else
          raw_body
        end

      _ ->
        raw_body
    end
  end

  defp encode_body(body) when is_binary(body), do: body
  defp encode_body(body), do: Json.encode!(body)

  defp put_resp_headers(conn, headers) do
    Enum.reduce(headers || [], conn, fn
      {k, v}, acc when is_binary(k) and is_binary(v) -> put_resp_header(acc, k, v)
      _, acc -> acc
    end)
  end
end
