defmodule MoyaDbBalancerTest do
  use ExUnit.Case

  test "returns error when no moya_db nodes are connected" do
    assert {:error, :no_nodes_available} = MoyaDbBalancer.NodeSelector.next_node()
  end
end
