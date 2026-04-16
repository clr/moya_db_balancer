defmodule MoyaDbBalancer.Backends.Adapter do
  @moduledoc """
  Behaviour for backend adapters that can satisfy proxied HTTP requests.
  """

  @callback handle_request(MoyaDbBalancer.proxy_request()) ::
              {:ok, MoyaDbBalancer.proxy_response()} | {:error, term()}
end
