defmodule MoyaDbBalancer.Json do
  @moduledoc false

  @spec encode!(term()) :: iodata()
  def encode!(value), do: Jason.encode!(value)
end
