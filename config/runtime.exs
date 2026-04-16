import Config

if config_env() == :prod do
  http_port = String.to_integer(System.get_env("MOYA_DB_BALANCER_PORT") || "9000")

  cluster_hosts =
    System.get_env("MOYA_DB_CLUSTER_HOSTS", "")
    |> String.split(",", trim: true)
    |> Enum.map(&String.to_atom/1)

  config :moya_db_balancer,
    http_port: http_port,
    cluster_hosts: cluster_hosts,
    backend: MoyaDbBalancer.Backends.MoyaDbRpc,
    remote_handler: {MoyaDB.API, :handle_request},
    cluster_topologies: [
      moya_db_nodes: [
        strategy: Cluster.Strategy.Epmd,
        config: [hosts: cluster_hosts]
      ]
    ]
end
