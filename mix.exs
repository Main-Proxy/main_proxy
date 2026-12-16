defmodule MainProxy.MixProject do
  use Mix.Project

  def project do
    [
      app: :main_proxy,
      version: "0.4.0",
      description:
        "Proxies requests to multiple apps. Useful for Gigalixir or Heroku deployment when just one web port is exposed. Works with phoenix endpoints, plugs, and websockets.",
      package: package(),
      elixir: "~> 1.16",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      docs: [extras: ["CHANGELOG.md"]],
      source_url: "https://github.com/Main-Proxy/main_proxy",
      homepage_url: "https://github.com/Main-Proxy/main_proxy"
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp package() do
    [
      name: "main_proxy",
      files: ["lib", "mix.exs", "README.md", "LICENSE.md", "CHANGELOG.md"],
      maintainers: ["Jason Axelson", "Jesse Shieh"],
      licenses: ["MIT"],
      links: %{GitHub: "https://github.com/Main-Proxy/main_proxy"}
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:phoenix, "~> 1.7"},

      # for hex.pm
      {:ex_doc, ">= 0.0.0", only: :dev},

      # test
      {:stream_data, "~> 1.1", only: [:dev, :test]},
      {:jason, "~> 1.0", only: :test}
    ] ++ server_deps()
  end

  # Both HTTP servers are optional. MAIN_PROXY_ONLY_ADAPTER=cowboy or =bandit
  # leaves the other one out, so the tests can run with a single server installed.
  defp server_deps do
    cowboy = {:plug_cowboy, ">= 2.6.0", optional: true}
    bandit = {:bandit, "~> 1.0", optional: true}

    case System.get_env("MAIN_PROXY_ONLY_ADAPTER") do
      unset when unset in [nil, ""] ->
        [cowboy, bandit]

      "cowboy" ->
        [cowboy]

      "bandit" ->
        [bandit]

      other ->
        Mix.raise("MAIN_PROXY_ONLY_ADAPTER must be cowboy or bandit, got: #{inspect(other)}")
    end
  end
end
