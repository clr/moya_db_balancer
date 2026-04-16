defmodule MoyaDbBalancerTest do
  use ExUnit.Case
  use Plug.Test

  setup do
    on_exit(fn ->
      Application.put_env(:moya_db_balancer, :cluster_hosts, [])
      Application.put_env(:moya_db_balancer, :remote_handler, {MoyaDB.API, :handle_request})
      Application.put_env(:moya_db_balancer, :backend, MoyaDbBalancer.Backends.MoyaDbRpc)
    end)

    :ok
  end

  test "returns error when no moya_db nodes are connected" do
    assert {:error, :no_nodes_available} = MoyaDbBalancer.NodeSelector.next_node()
  end

  test "router reads large request bodies without crashing" do
    body = String.duplicate("a", 8_100_000)

    conn =
      conn(:post, "/proxy", body)
      |> put_req_header("content-type", "application/octet-stream")
      |> MoyaDbBalancer.HttpRouter.call([])

    assert conn.status == 503
    assert Jason.decode!(conn.resp_body) == %{"error" => "no moya_db nodes are currently connected"}
  end

  test "connected nodes come from explicit cluster host configuration" do
    Application.put_env(:moya_db_balancer, :cluster_hosts, [:"moya_db_1@127.0.0.1", :"other@127.0.0.1"])

    assert MoyaDbBalancer.connected_moya_db_nodes() == []
  end

  test "metrics snapshot reflects recorded counters" do
    MoyaDbBalancer.Metrics.record_inbound()
    MoyaDbBalancer.Metrics.record_response(201)
    MoyaDbBalancer.Metrics.record_response(503)
    MoyaDbBalancer.Metrics.record_outbound("db-a")
    MoyaDbBalancer.Metrics.record_outbound("db-a")

    snapshot = MoyaDbBalancer.Metrics.snapshot()

    assert snapshot.inbound.from_workers_total == 1
    assert snapshot.inbound.responses == %{"2xx" => 1, "4xx" => 0, "5xx" => 1}
    assert snapshot.outbound.to_databases == [%{db_id: "db-a", count: 2}]
  end
end
