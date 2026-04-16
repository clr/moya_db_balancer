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
    case read_full_body(conn) do
      {:ok, raw_body, conn} ->
        MoyaDbBalancer.Metrics.record_inbound()

        request = %{
          method: conn.method,
          path: conn.request_path,
          query: conn.query_string,
          headers: conn.req_headers,
          raw_body: raw_body
        }

        case MoyaDbBalancer.dispatch(request) do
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

      {:error, reason, conn} ->
        MoyaDbBalancer.Metrics.record_response(400)

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(400, Json.encode!(%{error: "failed to read request body", reason: inspect(reason)}))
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

  defp read_full_body(conn, acc \\ []) do
    case read_body(conn) do
      {:ok, chunk, conn} ->
        {:ok, IO.iodata_to_binary(Enum.reverse([chunk | acc])), conn}

      {:more, chunk, conn} ->
        read_full_body(conn, [chunk | acc])

      {:error, reason} ->
        {:error, reason, conn}
    end
  end
end
