defmodule MoyaDbBalancer.NodeSelector do
  @moduledoc """
  Maintains asynchronously refreshed selection state for connected moya_db nodes.
  """

  use GenServer

  @name __MODULE__
  @nodes_table __MODULE__.Nodes
  @counter_index 1

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []),
    do: GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, @name))

  @spec next_node() :: {:ok, node()} | {:error, :no_nodes_available}
  def next_node do
    case current_nodes() do
      [] ->
        {:error, :no_nodes_available}

      nodes ->
        index = :atomics.add_get(counter_ref(), @counter_index, 1) - 1
        {:ok, Enum.at(nodes, rem(index, length(nodes)))}
    end
  end

  @impl true
  def init(:ok) do
    ensure_nodes_table!()
    :persistent_term.put(counter_key(), :atomics.new(1, []))
    :net_kernel.monitor_nodes(true)
    refresh_nodes()
    {:ok, %{}}
  end

  @impl true
  def handle_info({event, _node}, state) when event in [:nodeup, :nodedown] do
    refresh_nodes()
    {:noreply, state}
  end

  @impl true
  def handle_info({event, _node, _info}, state) when event in [:nodeup, :nodedown] do
    refresh_nodes()
    {:noreply, state}
  end

  defp current_nodes do
    case :ets.lookup(@nodes_table, :nodes) do
      [{:nodes, nodes}] -> nodes
      [] -> []
    end
  end

  defp refresh_nodes do
    :ets.insert(@nodes_table, {:nodes, MoyaDbBalancer.connected_moya_db_nodes()})
    :atomics.put(counter_ref(), @counter_index, 0)
  end

  defp ensure_nodes_table! do
    case :ets.whereis(@nodes_table) do
      :undefined -> :ets.new(@nodes_table, [:named_table, :protected, :set, read_concurrency: true])
      _tid -> :ok
    end
  end

  defp counter_ref do
    :persistent_term.get(counter_key())
  end

  defp counter_key do
    {__MODULE__, :counter}
  end
end
