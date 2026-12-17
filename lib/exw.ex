defmodule EXW do
  @moduledoc """
  Documentation for `EXW`.
  this is documentation, trust me
  """

  use Application
  require Logger

  def help() do
    IO.puts("""
    #### Elixir Weather Info Service Help ####
      Actions available inside iex:
      > restart e-paper display  -> send(:display, :restart)
      > update site html         -> send(:http_server, :update)
    """)
  end

  # impl: this function is a callback
  @impl true
  def start(_type, _args) do
    IO.puts("""
    ┌─────────────────────────┐
    │ Weather Info by Karmmah │
    │ on Raspberry Pi Zero    │
    │ using Elixir            │
    └─────────────────────────┘
    """)

    log(:info, "STARTING")
    # possible levels: :debug, :info, :warning, :error
    Logger.configure(level: :debug)
    log(:debug, "Mix env: #{Mix.env()}")

    children = [
      # ]
      {Registry, name: EXW, keys: :unique},
      %{id: :storage, start: {EXW.Storage, :start_link, [[name: :storage]]}},
      %{id: :display, start: {EXW.Display, :start_link, [[name: :display]]}},
      %{id: :http_server, start: {EXW.HTTPServer, :start_link, [[name: :http_server]]}},
      {Task.Supervisor, name: EXW.OWM_Supervisor, strategy: :one_for_one},
      %{id: :controller, start: {EXW.Controller, :start_link, [[name: :controller]]}}
      # {DynamicSupervisor, name: EXW.OWM_Supervisor, strategy: :one_for_one},
      # Supervisor.child_spec({Task, fn -> EXW.OWM.test() end}, restart: :transient)
    ]

    res = Supervisor.start_link(children, strategy: :one_for_one)
    log(:debug, "FINISHED START")
    res
    # Process.sleep(:infinity)
  end

  def log_msg(level, msg) do
    case level do
      :info -> Logger.info(msg)
      :debug -> Logger.debug(msg)
      :warning -> Logger.warning(msg)
      :error -> Logger.error(msg)
      _ -> :ok
    end
  end

  defp log(level, msg) do
    log_msg(level, "[#{__MODULE__}] " <> msg)
  end

  def read_api_key() do
    # TODO:
    # - check if file is available and throw error if not
    # {:ok, key} = File.read("owm_token.txt")
    # String.trim(key)
    File.read!("owm_token.txt")
    |> String.trim()
  end
end
