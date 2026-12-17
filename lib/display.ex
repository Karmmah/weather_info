defmodule EXW.Display do
  use GenServer

  # TODO:
  # - create system to display error messages on the display

  defp log(level, msg) do
    EXW.log_msg(level, "[#{__MODULE__}] " <> msg)
  end

  def start_link(opts) do
    GenServer.start_link(__MODULE__, [], opts)
  end

  @impl true
  def init(_init_args) do
    log(:debug, "initiating")

    port = open_port()

    {:ok, port}
  end

  def open_port() do
    # Port.open({:spawn, "python3 lib/epd.py"}, [
    Port.open({:spawn, "uv-venv/bin/python lib/epd.py"}, [
      # Port.open({:spawn, "uv-venv2/bin/python lib/epd.py"}, [
      :binary,
      :exit_status,
      :use_stdio,
      :stderr_to_stdout
    ])
  end

  @impl true
  def terminate(_reason, port) do
    log(:info, "terminating epd.py")
    Port.command(port, "terminate\n")
    Port.close(port)
  end

  @impl true
  def handle_info(:restart, port) do
    log(:info, "terminating current epd.py")

    try do
      Port.command(port, "terminate\n")

      receive do
        {_from_port, {:data, data}} -> log(:info, "epd.py final message: #{String.trim(data)}")
      end

      Port.close(port)
    rescue
      err -> log(:error, "port error: #{inspect(err)}")
    end

    log(:info, "starting new epd.py")
    port = open_port()

    send(self(), {:display, :weather})

    {:noreply, port}
  end

  def handle_info({_port, {:exit_status, status}}, port) do
    log(:error, "epd.py exited with #{status}")
    {:stop, :port_terminated, port}
  end

  def handle_info({:display, :weather}, port) do
    {current_data, forecast_data} = GenServer.call(:storage, :get_data)

    log(:info, "sending weather data to epd.py")

    data =
      Jason.encode!(%{
        command: :display,
        sub_command: :weather,
        current: current_data,
        forecast: forecast_data
      }) <> "\n"

    Port.command(port, data)
    {:noreply, port}
  end

  def handle_info({:display, :message, text}, port) do
    log(:info, "sending message to epd.py")

    data =
      Jason.encode!(%{
        command: :display,
        sub_command: :message,
        text: text
      }) <> "\n"

    Port.command(port, data)
    {:noreply, port}
  end

  def handle_info({_from_port, {:data, data}}, port) do
    log(:info, "epd.py sent: #{inspect(data)}")
    {:noreply, port}
  end
end
