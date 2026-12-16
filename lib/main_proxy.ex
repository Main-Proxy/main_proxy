defmodule MainProxy do
  @external_resource "README.md"

  @moduledoc "README.md"
             |> File.read!()
             |> String.split("<!-- MDOC !-->")
             |> Enum.fetch!(1)

  require Logger

  @doc false
  def should_start_server?() do
    # the server will be started in following situations:
    # - enable `server: true` option for main_proxy (by default)
    # - run `iex -S mix phx.server`
    # - run `mix phx.server`
    Application.get_env(:phoenix, :serve_endpoints, false) ||
      Application.get_env(:main_proxy, :server, true)
  end

  @adapters [Plug.Cowboy, Bandit]

  # Builds the child spec for each HTTP server process (one per configured scheme)
  @doc false
  def spec(handler_opts, callback_module) do
    adapter = adapter()

    Enum.reduce([:http, :https], [], fn scheme, result ->
      case Application.get_env(:main_proxy, scheme) do
        nil ->
          # no config for this scheme, that's ok, just skip
          result

        scheme_opts ->
          backends = Keyword.fetch!(handler_opts, :backends)
          opts = build_opts(scheme, scheme_opts, handler_opts, callback_module)

          # Only the port: the other options can hold TLS secrets such as `password:`.
          Logger.info(
            "[main_proxy] Listening on #{scheme} port #{opts[:port]} via #{inspect(adapter)}"
          )

          plug = {MainProxy.Plug, backends: backends}
          [adapter_child_spec(adapter, scheme, plug, opts) | result]
      end
    end)
  end

  defp adapter_child_spec(Plug.Cowboy, scheme, plug, opts) do
    {Plug.Cowboy, scheme: scheme, plug: plug, options: opts}
  end

  defp adapter_child_spec(Bandit, scheme, plug, opts) do
    {Bandit, [scheme: scheme, plug: plug] ++ opts}
  end

  # Returns the configured `:adapter`, or the first installed adapter when none
  # is configured. Plug.Cowboy is preferred so that projects with both
  # installed keep their existing server.
  @doc false
  def adapter do
    case Application.fetch_env(:main_proxy, :adapter) do
      {:ok, adapter} when adapter in @adapters ->
        ensure_adapter_loaded!(adapter)

      {:ok, adapter} ->
        raise ArgumentError,
              "unsupported :main_proxy :adapter #{inspect(adapter)}, " <>
                "expected one of: #{inspect(@adapters)}"

      :error ->
        Enum.find(@adapters, &Code.ensure_loaded?/1) ||
          raise "MainProxy requires an HTTP server. Add {:plug_cowboy, \"~> 2.6\"} " <>
                  "or {:bandit, \"~> 1.0\"} to your dependencies."
    end
  end

  defp ensure_adapter_loaded!(adapter) do
    if Code.ensure_loaded?(adapter) do
      adapter
    else
      raise "MainProxy is configured with adapter: #{inspect(adapter)}, but it is not " <>
              "available. Add it to your dependencies."
    end
  end

  defp build_opts(scheme, scheme_opts, _handler_opts, callback_module) do
    port = :proplists.get_value(:port, scheme_opts)

    opts =
      callback_module.merge_config(scheme,
        port: port_to_integer(port)
      )

    opts ++ :proplists.delete(:port, scheme_opts)
  end

  @doc false
  def default_fetch_backends do
    case Application.fetch_env(:main_proxy, :backends) do
      {:ok, backends} ->
        backends

      :error ->
        Logger.warning(
          "No backends specified. Either configure :main_proxy, :backends or define a " <>
            "`backend/0` function in your `Proxy` module."
        )
    end
  end

  # :undefined is what :proplist.get_value returns
  defp port_to_integer(:undefined),
    do: raise("port is missing from the main_proxy configuration")

  defp port_to_integer(port) when is_binary(port), do: String.to_integer(port)
  defp port_to_integer(port) when is_integer(port), do: port
end
