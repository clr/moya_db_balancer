defmodule MoyaDbBalancer.HttpRouter do
  @moduledoc """
  HTTP API entrypoint that forwards incoming requests to moya_db nodes.
  """

  use Plug.Router

  alias MoyaDbBalancer.Json

  plug(Plug.Logger)
  plug(Plug.Parsers, parsers: [:json], pass: ["application/json"], json_decoder: Jason)
  plug(:match)
  plug(:dispatch)

  get "/health" do
    payload = %{
      status: "ok",
      node: Node.self(),
      connected_nodes: MoyaDbBalancer.connected_moya_db_nodes()
    }

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Json.encode!(payload))
  end

  match _ do
    request = %{
      method: conn.method,
      path: conn.request_path,
      query: conn.query_string,
      headers: conn.req_headers,
      body: conn.body_params
    }

    case MoyaDbBalancer.call_remote(request) do
      {:ok, %{status: status, body: body}} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(status, Json.encode!(body))

      {:error, :no_nodes_available} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(503, Json.encode!(%{error: "no moya_db nodes are currently connected"}))

      {:error, reason} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(502, Json.encode!(%{error: inspect(reason)}))
    end
  end
end
