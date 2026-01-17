defmodule Albedo.TUI.State.Modal do
  @moduledoc """
  Modal dialog state operations for Plan and Analyze workflows.
  """

  alias Albedo.TUI.State

  @doc """
  Enter a modal dialog (plan or analyze).
  """
  def enter(%State{} = state, type) do
    default_path = if type == :analyze, do: File.cwd!(), else: ""

    modal_data = %{
      type: type,
      phase: :input,
      path: "",
      title: "",
      task: "",
      path_buffer: default_path,
      title_buffer: "",
      task_buffer: "",
      active_field: if(type == :analyze, do: :path, else: :title),
      cursor: if(type == :analyze, do: String.length(default_path), else: 0),
      logs: [],
      result: nil,
      current_agent: 0,
      total_agents: 0,
      agent_name: nil
    }

    %{
      state
      | mode: :modal,
        modal: type,
        modal_data: modal_data,
        modal_scroll: 0,
        modal_task_ref: nil
    }
  end

  @doc """
  Start the modal operation (transitions from input to running phase).
  """
  def start_operation(%State{modal_data: data} = state) do
    updated_data = %{
      data
      | phase: :running,
        path: data.path_buffer,
        title: data.title_buffer,
        task: data.task_buffer,
        logs: ["Starting #{data.type}..."]
    }

    %{state | modal_data: updated_data}
  end

  @doc """
  Add a log entry to the modal.
  """
  def add_log(%State{modal_data: nil} = state, _log), do: state

  def add_log(%State{modal_data: data} = state, log) do
    updated_data = %{data | logs: data.logs ++ [log]}
    %{state | modal_data: updated_data}
  end

  @doc """
  Update agent progress in the modal.
  """
  def update_agent_progress(%State{modal_data: nil} = state, _current, _total, _name),
    do: state

  def update_agent_progress(%State{modal_data: data} = state, current, total, name) do
    updated_data = %{data | current_agent: current, total_agents: total, agent_name: name}
    %{state | modal_data: updated_data}
  end

  @doc """
  Complete the modal operation.
  """
  def complete(%State{modal_data: nil} = state, _status, _result), do: state

  def complete(%State{modal_data: data} = state, status, result) do
    updated_data = %{data | phase: status, result: result}
    %{state | modal_data: updated_data}
  end

  @doc """
  Insert a character at cursor position in the active modal field.
  """
  def insert_char(%State{modal_data: data} = state, char) do
    {buffer_key, buffer} = get_active_buffer(data)
    cursor = data.cursor
    {before, after_cursor} = String.split_at(buffer, cursor)
    new_buffer = before <> char <> after_cursor
    updated_data = Map.put(data, buffer_key, new_buffer) |> Map.put(:cursor, cursor + 1)
    %{state | modal_data: updated_data}
  end

  @doc """
  Delete character before cursor in the active modal field.
  """
  def delete_char(%State{modal_data: %{cursor: 0}} = state), do: state

  def delete_char(%State{modal_data: data} = state) do
    {buffer_key, buffer} = get_active_buffer(data)
    cursor = data.cursor
    {before, after_cursor} = String.split_at(buffer, cursor)
    new_before = String.slice(before, 0, String.length(before) - 1)
    new_buffer = new_before <> after_cursor
    updated_data = Map.put(data, buffer_key, new_buffer) |> Map.put(:cursor, cursor - 1)
    %{state | modal_data: updated_data}
  end

  @doc """
  Move cursor left in modal field.
  """
  def move_cursor_left(%State{modal_data: data} = state) do
    updated_data = %{data | cursor: max(0, data.cursor - 1)}
    %{state | modal_data: updated_data}
  end

  @doc """
  Move cursor right in modal field.
  """
  def move_cursor_right(%State{modal_data: data} = state) do
    {_buffer_key, buffer} = get_active_buffer(data)
    updated_data = %{data | cursor: min(String.length(buffer), data.cursor + 1)}
    %{state | modal_data: updated_data}
  end

  @field_cycle_analyze [:path, :title, :task]
  @field_cycle_plan [:title, :task]

  @doc """
  Move to the next modal field.
  """
  def next_field(%State{modal: modal_type, modal_data: data} = state) do
    cycle = field_cycle(modal_type)
    next = cycle_field(data.active_field, cycle, :forward)
    buffer = get_buffer_for_field(data, next)
    updated_data = %{data | active_field: next, cursor: String.length(buffer)}
    %{state | modal_data: updated_data}
  end

  @doc """
  Move to the previous modal field.
  """
  def prev_field(%State{modal: modal_type, modal_data: data} = state) do
    cycle = field_cycle(modal_type)
    prev = cycle_field(data.active_field, cycle, :backward)
    buffer = get_buffer_for_field(data, prev)
    updated_data = %{data | active_field: prev, cursor: String.length(buffer)}
    %{state | modal_data: updated_data}
  end

  defp field_cycle(:analyze), do: @field_cycle_analyze
  defp field_cycle(_), do: @field_cycle_plan

  defp cycle_field(current, cycle, direction) do
    idx = Enum.find_index(cycle, &(&1 == current)) || 0
    len = length(cycle)

    next_idx =
      case direction do
        :forward -> rem(idx + 1, len)
        :backward -> rem(idx - 1 + len, len)
      end

    Enum.at(cycle, next_idx)
  end

  defp get_buffer_for_field(data, :path), do: data.path_buffer
  defp get_buffer_for_field(data, :title), do: data.title_buffer
  defp get_buffer_for_field(data, :task), do: data.task_buffer

  @doc """
  Exit the modal and return to normal mode.
  """
  def exit(%State{} = state) do
    %{
      state
      | mode: :normal,
        modal: nil,
        modal_data: nil,
        modal_scroll: 0,
        modal_task_ref: nil
    }
  end

  @doc """
  Scroll modal logs up.
  """
  def scroll_up(%State{modal_scroll: scroll} = state) do
    %{state | modal_scroll: max(0, scroll - 1)}
  end

  @doc """
  Scroll modal logs down.
  """
  def scroll_down(%State{modal_data: nil} = state), do: state

  def scroll_down(%State{modal_scroll: scroll, modal_data: data} = state) do
    max_scroll = max(0, length(data.logs) - 1)
    %{state | modal_scroll: min(max_scroll, scroll + 1)}
  end

  defp get_active_buffer(%{active_field: :path, path_buffer: buffer}),
    do: {:path_buffer, buffer}

  defp get_active_buffer(%{active_field: :title, title_buffer: buffer}),
    do: {:title_buffer, buffer}

  defp get_active_buffer(%{active_field: :task, task_buffer: buffer}),
    do: {:task_buffer, buffer}
end
