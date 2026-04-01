# MoyaDbBalancer

`moya_db_balancer` is an Elixir OTP service that:

- joins a cluster of `moya_db` Erlang nodes
- hot-loads configured API modules from connected `moya_db` nodes
- exposes an HTTP API and round-robins each request to a connected `moya_db` node over `:rpc`

## Run

Install dependencies:

```bash
mix deps.get
```

Start a distributed node:

```bash
MOYA_DB_CLUSTER_HOSTS="moya_db_1@127.0.0.1,moya_db_2@127.0.0.1" \
MOYA_DB_BALANCER_PORT=4000 \
iex --name moya_db_balancer@127.0.0.1 --cookie moya_cookie -S mix
```

## Configuration

The app is configured in `config/config.exs`:

- `MOYA_DB_BALANCER_PORT` - local HTTP API port (default `4000`)
- `MOYA_DB_CLUSTER_HOSTS` - comma-delimited distributed Erlang node names to join
- `:api_modules` - modules to hot-load from connected `moya_db` nodes (default `[MoyaDb.API]`)
- `:remote_handler` - `{module, function}` invoked through `:rpc` for each API request

## HTTP Endpoints

- `GET /health` - local node and currently connected `moya_db` nodes
- `ANY /*` - proxied to the configured remote handler using round-robin node selection

