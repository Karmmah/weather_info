defmodule EXW.Storage do
  use GenServer

  require Jason

  defp log(level, msg) do
    EXW.log_msg(level, "[#{__MODULE__}] " <> msg)
  end

  def start_link(opts) do
    GenServer.start_link(__MODULE__, [], opts)
  end

  @impl true
  def init(_init_state) do
    log(:debug, "initiating")

    state = %{
      current_data: [],
      forecast_data: []
    }

    {:ok, state}
  end

  @impl true
  def handle_call(:get_data, _from, state) do
    {:reply, {state.current_data, state.forecast_data}, state}
  end

  def handle_call({:fetch_data, locations, api_key}, _from, state) do
    log(:info, "fetching weather data for locations #{inspect(locations)}")

    case get_weather_data(locations, api_key) do
      {:ok, {current_data, forecast_data}} ->
        new_state =
          state
          |> Map.put(:current_data, current_data)
          |> Map.put(:forecast_data, forecast_data)

        {:reply, {:ok, "success"}, new_state}

      {:error, reason} ->
        {:reply, {:error, "storage get weather data failed, because #{reason}"}, state}
    end
  end

  @impl true
  def handle_info({:update_current, new_current_data}, state) do
    log(:info, "updating current data with #{inspect(new_current_data)}")

    if state.current_data != [] do
      content =
        state.current_data
        # |> Jason.encode_to_iodata!()
        |> Jason.encode!()

      log(:debug, "saving current content #{inspect(content)}")
      File.write!("exw_log.jsonl", content <> "\n", [:append])
      # File.write!("exw_log.jsonl", content, [:append])
      # File.write!("exw_log.jsonl", "\n", [:append])
    end

    state = Map.put(state, :current_data, new_current_data)
    log(:debug, "finished")
    {:noreply, state}
  end

  def handle_info({:update_forecast, new_forecast_data}, state) do
    log(:info, "updating forecast data with #{inspect(new_forecast_data)}")
    # log(:info, "updating forecast data #{inspect(new_forecast_data)}")

    # save the forecast to disk once per day
    if state.forecast_data != [] and DateTime.utc_now().hour == 0 do
      content =
        state.forecast_data
        |> Jason.encode!()

      log(:debug, "saving forecast content #{inspect(content)}")
      File.write!("exw_log.jsonl", content <> "\n", [:append])
    end

    state = Map.put(state, :forecast_data, new_forecast_data)
    log(:debug, "finished")
    {:noreply, state}
  end

  ## TODO remove when call version is implemented
  # def handle_info({:fetch_data, locations, api_key}, state) do
  #  log(:info, "fetching weather data for all locations")
  #  {current_data, forecast_data} = get_weather_data(locations, api_key)

  #  state =
  #    state
  #    |> Map.put(:current_data, current_data)
  #    |> Map.put(:forecast_data, forecast_data)

  #  {:noreply, state}
  # end

  def handle_info(other, state) do
    log(:error, "unknown command given: #{inspect(other)}")
    {:noreply, state}
  end

  def get_weather_data(locations, api_key) do
    # async so current and forecast data can be fetched simultaneously
    get_current_task =
      Task.Supervisor.async_nolink(EXW.OWM_Supervisor, fn ->
        EXW.Storage.get_current_weather_data(locations, api_key)
      end)

    get_forecast_task =
      Task.Supervisor.async_nolink(EXW.OWM_Supervisor, fn ->
        EXW.Storage.get_forecast_weather_data(locations, api_key)
      end)

    try do
      # {Task.await(get_current_task, 5000), Task.await(get_forecast_task, 5000)}
      with curr_task_res <- Task.await(get_current_task, 5000),
           forec_task_res <- Task.await(get_forecast_task, 5000),
           do: {:ok, {curr_task_res, forec_task_res}}
    rescue
      e -> {:error, e}
    end
  end

  def get_current_weather_data(locations, api_key) do
    # async so data can be fetched for all locations simultaneously
    tasks =
      Enum.map(locations, fn loc ->
        Task.Supervisor.async_nolink(EXW.OWM_Supervisor, fn ->
          EXW.OWM.fetch_current_weather_data(loc, api_key)
        end)
      end)

    Enum.reduce(tasks, [], fn task, acc ->
      case Task.await(task, 5000) do
        {:ok, result} ->
          [result | acc]

        {:error, reason} ->
          log(:error, "Task failed #{inspect(reason)}")
          acc

        {:exit, reason} ->
          log(:error, "Task failed #{inspect(reason)}")
          acc
      end
    end)
  end

  @doc """
    helper function: get forecast weather data for all locations simultaneously
  """
  def get_forecast_weather_data(locations, api_key) do
    tasks =
      Enum.map(locations, fn loc ->
        Task.Supervisor.async_nolink(EXW.OWM_Supervisor, fn ->
          EXW.OWM.fetch_forecast_weather_data(loc, api_key)
        end)
      end)

    Enum.reduce(tasks, [], fn task, acc ->
      case Task.await(task, 5000) do
        {:ok, result} ->
          [result | acc]

        {:error, reason} ->
          log(:error, "Task failed #{inspect(reason)}")
          acc

        {:exit, reason} ->
          log(:error, "Task failed #{inspect(reason)}")
          acc
      end
    end)
  end

  # terminate is called when the process is stopped externally
  # def terminate(_reason, state) do
  # end
end
