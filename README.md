# MainProxy

<!-- MDOC !-->

Route requests to other Phoenix Endpoints or Plugs with WebSocket support.

> This library is useful for Gigalixir, Render, Heroku or other deployments where only one web port is exposed.

## Installation

Add MainProxy and a web server to your dependencies in `mix.exs`. MainProxy works with
[Bandit](https://hexdocs.pm/bandit/) or [Plug.Cowboy](https://hexdocs.pm/plug_cowboy/).

> If you are running an umbrella project, adding MainProxy as a dependency at the root `mix.exs` won't work. Instead, either add it to one of your child apps or create a new child app solely for the proxy.

```elixir
def deps do
  [
    {:main_proxy, "~> 0.4"},
    {:bandit, "~> 1.0"}
    # or: {:plug_cowboy, "~> 2.6"}
  ]
end
```

## Usage

Configure the server and listening options for MainProxy. Set `:adapter` to the server you
installed, `Bandit` or `Plug.Cowboy`:

```elixir
config :main_proxy,
  adapter: Bandit,
  http: [port: 4080],
  https: [port: 4443]
```

Create a proxy module which configures backends:

```elixir
defmodule MyApp.Proxy do
  use MainProxy.Proxy

  @impl MainProxy.Proxy
  def backends do
    [
      %{
        domain: "my-cool-app.com",
        phoenix_endpoint: MyAppWeb.Endpoint
      },
      %{
        domain: "members.my-cool-app.com",
        phoenix_endpoint: MyAppMembersWeb.Endpoint
      },
      %{
        verb: ~r/get/i,
        path: ~r{^/main-proxy-plug-test$},
        plug: MainProxy.Plug.Test,
        opts: [1, 2, 3]
      }
    ]
  end
end
```

> Backends can also be configured via configuration:
>
> ```elixir
> config :main_proxy,
>   http: [port: 4080],
>   https: [port: 4443],
>   backends: [
>     # ...
>   ]
> ```
>
> But, it's not the recommended way.

Add above created proxy module to the supervision tree:

```elixir
children = [
  # ... other children
  MyApp.Proxy,
]
```

Configure all endpoints to not start a server in order to avoid endpoints bypassing MainProxy:

```elixir
# ...
config :my_app, MyAppWeb.Endpoint, server: false
config :my_app_members, MyAppMembersWeb.Endpoint, server: false
```

## Releases in an Umbrella Project

If you are running an umbrella project and you have chosen to add it as one of your child apps, then
you will need to add your proxy child app (in this example named `:my_proxy`) to the releases
specification in your umbrella's `mix.exs` file in order for MainProxy to work correctly in your
releases. There's some more discussion about this in this [ElixirForum post](https://elixirforum.com/t/how-can-you-run-multiple-applications-on-one-beam-instance-with-mainproxy/69419/4)

```elixir
deps: deps(),
releases: releases()
...

defp releases do
  [
    my_app: [
      applications: [
        my_proxy: :permanent
        ...
      ]
    ]
  ]
end
```

## Available Configuration Options

- `:adapter` - `Bandit` or `Plug.Cowboy`. Defaults to `Plug.Cowboy` if it's installed, otherwise `Bandit`.
- `:http` - options for the HTTP server, passed to the adapter. See the
  [Bandit options](https://hexdocs.pm/bandit/Bandit.html#t:options/0) or
  [Plug.Cowboy options](https://hexdocs.pm/plug_cowboy/Plug.Cowboy.html#module-options).
- `:https` - options for the HTTPS server, in the same format as `:http`.
- `:server` - `true` by default. If you are running application with `mix phx.server`, this option is ignored, and the server will always be started.
- `:backends` - the rule for routing requests:
  - `:domain`
  - `:verb`
  - `:host`
  - `:path`
  - `:phoenix_endpoint` / `:plug`
  - `:opts` - only for `:plug`
- `:log_requests` - `true` by default. Log the requests or not.

<!-- MDOC !-->

## How does MainProxy work?

1. MainProxy starts a Bandit or Cowboy server that sends every request to `MainProxy.Plug`.
2. The plug checks the verb, host and path of the request, and compares them to the supplied configuration to determine where to route the request.
3. If the backend that matched is a `phoenix_endpoint`, MainProxy calls your app's Endpoint. WebSockets work with both Bandit and Cowboy.
4. If the backend that matched is a `plug`, MainProxy calls the plug as normal.
5. If no backend is matched, a text response with a status code of 404 is returned.

## Development

`config/dev.exs` routes `foo.127.0.0.1.nip.io` to a test plug. Start a proxy that uses it:

```bash
iex -S mix
iex> defmodule DevProxy, do: use(MainProxy.Proxy)
iex> DevProxy.start_link()
```

Then, from another terminal:

```bash
curl -i foo.127.0.0.1.nip.io:4000  # 200 from the test plug
curl -i localhost:4000             # 404: no backend matches
```

## Thanks

This library is based on:

- [master_proxy](https://github.com/wojtekmach/acme_bank/tree/master/apps/master_proxy) application inside the [acme_bank](https://github.com/wojtekmach/acme_bank) project from [wojtekmach](https://github.com/wojtekmach).
- [master_proxy.ex](https://gist.github.com/Gazler/fe7ed5dc598250002dfe) from [Gazler](https://github.com/Gazler).
