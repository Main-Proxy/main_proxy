import Config

config :main_proxy,
  http: [:inet6, port: System.get_env("PORT") || 4000],
  backends: [
    %{
      verb: ~r/GET/i,
      host: ~r/^foo\.127\.0\.0\.1\.nip\.io$/,
      path: ~r/\/.*/,
      plug: MainProxy.Plug.Test
    }
  ]
