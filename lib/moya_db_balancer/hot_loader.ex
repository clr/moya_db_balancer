defmodule MoyaDbBalancer.HotLoader do
  @moduledoc """
  Pulls configured API modules from connected moya_db nodes and loads them locally.
  """

  use GenServer
  require Logger

  @refresh_ms 5_000

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, :ok, opts)

  @impl true
  def init(:ok) do
    Process.send_after(self(), :refresh, 0)
    {:ok, %{loaded: MapSet.new()}}
  end

  @impl true
  def handle_info(:refresh, state) do
    state = refresh_modules(state)
    Process.send_after(self(), :refresh, @refresh_ms)
    {:noreply, state}
  end

  defp refresh_modules(state) do
    modules = Application.get_env(:moya_db_balancer, :api_modules, [])

    Enum.reduce(modules, state, fn module, acc ->
      maybe_load_module(module, acc)
    end)
  end

  defp maybe_load_module(module, state) do
    case fetch_object_code(module) do
      {:ok, binary, source} ->
        :code.purge(module)
        :code.delete(module)

        case :code.load_binary(module, source, binary) do
          {:module, ^module} ->
            %{state | loaded: MapSet.put(state.loaded, module)}

          error ->
            Logger.warning("hot-load failed for #{inspect(module)}: #{inspect(error)}")
            state
        end

      {:error, reason} ->
        if MapSet.member?(state.loaded, module) do
          Logger.warning("hot-load refresh failed for #{inspect(module)}: #{inspect(reason)}")
        end

        state
    end
  end

  defp fetch_object_code(module) do
    MoyaDbBalancer.connected_moya_db_nodes()
    |> Enum.find_value({:error, :no_module_source}, fn node ->
      case :rpc.call(node, :code, :get_object_code, [module], 8_000) do
        {^module, binary, source} when is_binary(binary) -> {:ok, binary, source}
        _ -> false
      end
    end)
  end
end
