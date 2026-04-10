defmodule MoyaDbBalancer.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    topologies = Application.get_env(:moya_db_balancer, :cluster_topologies, [])
    http_port = Application.fetch_env!(:moya_db_balancer, :http_port)

    children = [
      {Cluster.Supervisor, [topologies, [name: MoyaDbBalancer.ClusterSupervisor]]},
      {MoyaDbBalancer.NodeSelector, []},
      {MoyaDbBalancer.Metrics, []},
      {MoyaDbBalancer.HotLoader, []},
      {Plug.Cowboy, scheme: :http, plug: MoyaDbBalancer.HttpRouter, options: [port: http_port]}
    ]

    opts = [strategy: :one_for_one, name: MoyaDbBalancer.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
