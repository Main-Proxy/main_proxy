defmodule MainProxy.ServerTest do
  use ExUnit.Case, async: false

  @port 5910

  # CI also runs the tests with only one of the servers installed.
  @installed_adapters Enum.filter([Plug.Cowboy, Bandit], &Code.ensure_loaded?/1)
  @missing_adapters [Plug.Cowboy, Bandit] -- @installed_adapters

  defmodule TestProxy do
    use MainProxy.Proxy

    @impl MainProxy.Proxy
    def backends do
      [
        %{path: ~r{^/plug$}, plug: MainProxy.Plug.Test},
        %{phoenix_endpoint: MainProxy.Test.Endpoint}
      ]
    end
  end

  setup do
    previous = Application.get_all_env(:main_proxy)
    Application.put_env(:main_proxy, :http, port: @port)
    Application.delete_env(:main_proxy, :https)

    on_exit(fn ->
      Application.delete_env(:main_proxy, :adapter)

      for {key, value} <- previous, key in [:http, :https, :adapter] do
        Application.put_env(:main_proxy, key, value)
      end
    end)

    start_supervised!(MainProxy.Test.Endpoint)
    :ok
  end

  for adapter <- @installed_adapters do
    # Cowboy sends a `server: Cowboy` header and Bandit sends no server header,
    # which shows which server answered.
    cowboy_server? = adapter == Plug.Cowboy

    describe "with #{inspect(adapter)}" do
      setup do
        Application.put_env(:main_proxy, :adapter, unquote(adapter))
        start_supervised!(TestProxy)
        :ok
      end

      test "builds a child spec for the configured adapter" do
        assert [{unquote(adapter), _opts}] = MainProxy.spec([backends: []], TestProxy)
      end

      test "answers with the configured adapter" do
        [head, _body] = String.split(raw_get("/"), "\r\n\r\n", parts: 2)
        assert head =~ ~r/^server: Cowboy\r?$/mi == unquote(cowboy_server?)
      end

      test "routes requests to a phoenix endpoint" do
        assert {200, "{}"} = http_get("/")
      end

      test "routes requests to a plug" do
        assert {200, "conn: " <> _} = http_get("/plug")
      end

      test "upgrades websocket connections to a phoenix endpoint" do
        assert "HTTP/1.1 101 " <> _ = websocket_upgrade("/socket/websocket?vsn=2.0.0")
      end
    end
  end

  describe "adapter/0" do
    test "defaults to Plug.Cowboy if installed, else Bandit" do
      Application.delete_env(:main_proxy, :adapter)
      assert MainProxy.adapter() == hd(@installed_adapters)
    end

    for adapter <- @missing_adapters do
      test "raises when the configured #{inspect(adapter)} is not installed" do
        Application.put_env(:main_proxy, :adapter, unquote(adapter))

        assert_raise RuntimeError,
                     ~r/adapter: #{inspect(unquote(adapter))}, but it is not available/,
                     fn ->
                       MainProxy.adapter()
                     end
      end
    end

    test "rejects unsupported adapters" do
      Application.put_env(:main_proxy, :adapter, :not_a_server)

      assert_raise ArgumentError, ~r/unsupported :main_proxy :adapter :not_a_server/, fn ->
        MainProxy.adapter()
      end
    end
  end

  defp http_get(path) do
    [head, body] = String.split(raw_get(path), "\r\n\r\n", parts: 2)
    ["HTTP/1.1", status | _] = String.split(head, " ", parts: 3)
    {String.to_integer(status), body}
  end

  defp raw_get(path) do
    raw_request([
      "GET #{path} HTTP/1.1\r\n",
      "Host: localhost\r\n",
      "Connection: close\r\n\r\n"
    ])
  end

  defp raw_request(request) do
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", @port, [:binary, active: false])
    :ok = :gen_tcp.send(socket, request)
    response = recv_all(socket, "")
    :gen_tcp.close(socket)
    response
  end

  defp recv_all(socket, acc) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> recv_all(socket, acc <> data)
      {:error, :closed} -> acc
    end
  end

  defp websocket_upgrade(path) do
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", @port, [:binary, active: false])

    :ok =
      :gen_tcp.send(socket, [
        "GET #{path} HTTP/1.1\r\n",
        "Host: localhost\r\n",
        "Upgrade: websocket\r\n",
        "Connection: Upgrade\r\n",
        "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n",
        "Sec-WebSocket-Version: 13\r\n\r\n"
      ])

    {:ok, response} = :gen_tcp.recv(socket, 0, 5_000)
    :gen_tcp.close(socket)
    response
  end
end
