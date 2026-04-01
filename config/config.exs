import Config

config :moya_db_balancer,
  http_port: String.to_integer(System.get_env("MOYA_DB_BALANCER_PORT") || "4000"),
  api_modules: [MoyaDb.API],
  remote_handler: {MoyaDb.API, :handle_request},
  cluster_topologies: [
    moya_db_nodes: [
      strategy: Cluster.Strategy.Epmd,
      config: [
        hosts:
          System.get_env("MOYA_DB_CLUSTER_HOSTS", "")
          |> String.split(",", trim: true)
          |> Enum.map(&String.to_atom/1)
      ]
    ]
  ]
