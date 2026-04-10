defmodule MoyaDbBalancer.Metrics do
  @moduledoc false

  use GenServer

  @name __MODULE__
  @window_ms 1_000

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, @name))

  def record_inbound, do: GenServer.cast(@name, {:event, :inbound, nil})
  def record_response(status), do: GenServer.cast(@name, {:event, :response, status})
  def record_outbound(db_id), do: GenServer.cast(@name, {:event, :outbound, db_id})
  def snapshot, do: GenServer.call(@name, :snapshot)

  @impl true
  def init(:ok), do: {:ok, []}

  @impl true
  def handle_cast({:event, kind, value}, state) do
    now = System.system_time(:millisecond)
    {:noreply, prune([{now, kind, value} | state], now)}
  end

  @impl true
  def handle_call(:snapshot, _from, state) do
    now = System.system_time(:millisecond)
    windowed = prune(state, now)

    inbound_total = Enum.count(windowed, fn {_t, kind, _v} -> kind == :inbound end)

    responses = %{
      "2xx" => bucket(windowed, 200, 299),
      "4xx" => bucket(windowed, 400, 499),
      "5xx" => bucket(windowed, 500, 599)
    }

    to_databases =
      windowed
      |> Enum.filter(fn {_t, kind, v} -> kind == :outbound and is_binary(v) end)
      |> Enum.reduce(%{}, fn {_t, _k, db_id}, acc -> Map.update(acc, db_id, 1, &(&1 + 1)) end)
      |> Enum.map(fn {db_id, count} -> %{db_id: db_id, count: count} end)

    payload = %{
      window_ms: @window_ms,
      timestamp: now,
      role: "load-balancer",
      balancer_id: System.get_env("MOYA_DB_BALANCER_ID") || Atom.to_string(Node.self()),
      inbound: %{
        from_workers_total: inbound_total,
        responses: responses
      },
      outbound: %{
        to_databases: to_databases
      }
    }

    {:reply, payload, windowed}
  end

  defp prune(state, now), do: Enum.filter(state, fn {t, _k, _v} -> now - t <= @window_ms end)

  defp bucket(state, min, max) do
    Enum.count(state, fn {_t, kind, status} ->
      kind == :response and is_integer(status) and status >= min and status <= max
    end)
  end
end
