defmodule MoyaDbBalancer.NodeSelector do
  @moduledoc """
  Maintains round-robin selection state for connected moya_db nodes.
  """

  use GenServer

  @name __MODULE__

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []),
    do: GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, @name))

  @spec next_node() :: {:ok, node()} | {:error, :no_nodes_available}
  def next_node, do: GenServer.call(@name, :next_node)

  @impl true
  def init(:ok), do: {:ok, %{nodes: [], index: 0}}

  @impl true
  def handle_call(:next_node, _from, state) do
    nodes = MoyaDbBalancer.connected_moya_db_nodes()

    case nodes do
      [] ->
        {:reply, {:error, :no_nodes_available}, %{state | nodes: [], index: 0}}

      _ ->
        index = rem(state.index, length(nodes))
        selected = Enum.at(nodes, index)
        {:reply, {:ok, selected}, %{state | nodes: nodes, index: index + 1}}
    end
  end
end
