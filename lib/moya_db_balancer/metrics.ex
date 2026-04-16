defmodule MoyaDbBalancer.Metrics do
  @moduledoc false

  use GenServer

  @name __MODULE__
  @window_ms 1_000
  @counters_table __MODULE__.Counters
  @outbound_table __MODULE__.Outbound
  @window_key :window_started_at

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, @name))

  def record_inbound, do: update_counter(@counters_table, :inbound_total)

  def record_response(status) when is_integer(status) do
    bucket =
      cond do
        status in 200..299 -> :responses_2xx
        status in 400..499 -> :responses_4xx
        status in 500..599 -> :responses_5xx
        true -> nil
      end

    if bucket, do: update_counter(@counters_table, bucket)
  end

  def record_response(_status), do: :ok

  def record_outbound(db_id) when is_binary(db_id), do: update_counter(@outbound_table, db_id)
  def record_outbound(_db_id), do: :ok

  def snapshot do
    now = System.system_time(:millisecond)

    to_databases =
      @outbound_table
      |> :ets.tab2list()
      |> Enum.map(fn {db_id, count} -> %{db_id: db_id, count: count} end)

    %{
      window_ms: @window_ms,
      timestamp: now,
      role: "load-balancer",
      balancer_id: System.get_env("MOYA_DB_BALANCER_ID") || Atom.to_string(Node.self()),
      inbound: %{
        from_workers_total: lookup_counter(@counters_table, :inbound_total),
        responses: %{
          "2xx" => lookup_counter(@counters_table, :responses_2xx),
          "4xx" => lookup_counter(@counters_table, :responses_4xx),
          "5xx" => lookup_counter(@counters_table, :responses_5xx)
        }
      },
      outbound: %{
        to_databases: to_databases
      }
    }
  end

  @impl true
  def init(:ok) do
    ensure_tables!()
    reset_window()
    {:ok, schedule_reset()}
  end

  @impl true
  def handle_info(:reset_window, timer_ref) do
    if timer_ref, do: Process.cancel_timer(timer_ref, async: true, info: false)
    reset_window()
    {:noreply, schedule_reset()}
  end

  defp schedule_reset do
    Process.send_after(self(), :reset_window, @window_ms)
  end

  defp reset_window do
    now = System.system_time(:millisecond)
    :ets.delete_all_objects(@counters_table)
    :ets.delete_all_objects(@outbound_table)
    :ets.insert(@counters_table, [{@window_key, now}, {:inbound_total, 0}, {:responses_2xx, 0}, {:responses_4xx, 0}, {:responses_5xx, 0}])
  end

  defp ensure_tables! do
    ensure_table!(@counters_table)
    ensure_table!(@outbound_table)
  end

  defp ensure_table!(table) do
    case :ets.whereis(table) do
      :undefined -> :ets.new(table, [:named_table, :public, :set, read_concurrency: true, write_concurrency: true])
      _tid -> :ok
    end
  end

  defp update_counter(table, key) do
    :ets.update_counter(table, key, {2, 1}, {key, 0})
    :ok
  rescue
    ArgumentError -> :ok
  end

  defp lookup_counter(table, key) do
    case :ets.lookup(table, key) do
      [{^key, count}] when is_integer(count) -> count
      _ -> 0
    end
  end
end
