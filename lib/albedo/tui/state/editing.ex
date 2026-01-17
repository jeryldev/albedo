defmodule Albedo.TUI.State.Editing do
  @moduledoc """
  Editing state operations for edit mode, input mode, and confirm dialogs.
  """

  alias Albedo.TUI.State

  @ticket_editable_fields [
    :title,
    :status,
    :type,
    :priority,
    :estimate,
    :labels,
    :description,
    :acceptance_criteria,
    :implementation_notes
  ]
  @research_editable_fields [:title, :description]

  def editable_fields, do: @ticket_editable_fields
  def research_editable_fields, do: @research_editable_fields

  def editable_fields_for(%State{detail_content: :research}), do: @research_editable_fields
  def editable_fields_for(_state), do: @ticket_editable_fields

  @doc """
  Enter edit mode for the current ticket or research file.
  """
  def enter_edit_mode(%State{detail_content: :research} = state) do
    case State.current_research_file(state) do
      nil ->
        state

      file ->
        title = file.title || ""

        %{
          state
          | mode: :edit,
            edit_field: :title,
            edit_buffer: title,
            edit_cursor: String.length(title),
            detail_scroll: 0
        }
    end
  end

  def enter_edit_mode(%State{} = state) do
    case State.current_ticket(state) do
      nil ->
        state

      ticket ->
        title = ticket.title || ""

        %{
          state
          | mode: :edit,
            edit_field: :title,
            edit_buffer: title,
            edit_cursor: String.length(title)
        }
    end
  end

  @doc """
  Exit edit mode.
  """
  def exit_edit_mode(%State{} = state) do
    %{
      state
      | mode: :normal,
        edit_field: nil,
        edit_buffer: nil,
        edit_cursor: 0
    }
  end

  @doc """
  Move to the next editable field.
  """
  def next_edit_field(%State{edit_field: current} = state) do
    fields = editable_fields_for(state)
    current_idx = Enum.find_index(fields, &(&1 == current)) || 0
    next_idx = rem(current_idx + 1, length(fields))
    next_field = Enum.at(fields, next_idx)

    item = get_current_item(state)
    value = get_field_value(item, next_field)

    %{
      state
      | edit_field: next_field,
        edit_buffer: value,
        edit_cursor: String.length(value),
        detail_scroll: 0
    }
  end

  @doc """
  Move to the previous editable field.
  """
  def prev_edit_field(%State{edit_field: current} = state) do
    fields = editable_fields_for(state)
    current_idx = Enum.find_index(fields, &(&1 == current)) || 0
    prev_idx = if current_idx == 0, do: length(fields) - 1, else: current_idx - 1
    prev_field = Enum.at(fields, prev_idx)

    item = get_current_item(state)
    value = get_field_value(item, prev_field)

    %{
      state
      | edit_field: prev_field,
        edit_buffer: value,
        edit_cursor: String.length(value),
        detail_scroll: 0
    }
  end

  @doc """
  Insert a character at cursor position in edit buffer.
  """
  def insert_char(%State{edit_buffer: buffer, edit_cursor: cursor} = state, char) do
    {before, after_cursor} = String.split_at(buffer, cursor)
    new_buffer = before <> char <> after_cursor

    %{state | edit_buffer: new_buffer, edit_cursor: cursor + String.length(char)}
  end

  @doc """
  Delete character before cursor in edit buffer.
  """
  def delete_char(%State{edit_buffer: buffer, edit_cursor: cursor} = state) do
    if cursor > 0 do
      {before, after_cursor} = String.split_at(buffer, cursor)
      new_before = String.slice(before, 0, String.length(before) - 1)
      new_buffer = new_before <> after_cursor

      %{state | edit_buffer: new_buffer, edit_cursor: cursor - 1}
    else
      state
    end
  end

  @doc """
  Move edit cursor left.
  """
  def move_cursor_left(%State{edit_cursor: cursor} = state) do
    %{state | edit_cursor: max(0, cursor - 1)}
  end

  @doc """
  Move edit cursor right.
  """
  def move_cursor_right(%State{edit_buffer: buffer, edit_cursor: cursor} = state) do
    %{state | edit_cursor: min(String.length(buffer), cursor + 1)}
  end

  @doc """
  Move cursor to start of buffer.
  """
  def cursor_home(%State{} = state) do
    %{state | edit_cursor: 0}
  end

  @doc """
  Move cursor to end of buffer.
  """
  def cursor_end(%State{edit_buffer: buffer} = state) do
    %{state | edit_cursor: String.length(buffer)}
  end

  @doc """
  Move cursor up one line in multi-line buffer.
  """
  def move_cursor_up(%State{edit_buffer: buffer, edit_cursor: cursor} = state) do
    lines = String.split(buffer, "\n")
    {current_line, col} = cursor_to_line_col(buffer, cursor)

    if current_line > 0 do
      prev_line = Enum.at(lines, current_line - 1)
      prev_line_len = String.length(prev_line)
      new_col = min(col, prev_line_len)
      new_cursor = line_col_to_cursor(lines, current_line - 1, new_col)
      new_scroll = adjust_scroll_for_cursor(state, lines, current_line - 1)

      %{state | edit_cursor: new_cursor, detail_scroll: new_scroll}
    else
      state
    end
  end

  @doc """
  Move cursor down one line in multi-line buffer.
  """
  def move_cursor_down(%State{edit_buffer: buffer, edit_cursor: cursor} = state) do
    lines = String.split(buffer, "\n")
    {current_line, col} = cursor_to_line_col(buffer, cursor)

    if current_line < length(lines) - 1 do
      next_line = Enum.at(lines, current_line + 1)
      next_line_len = String.length(next_line)
      new_col = min(col, next_line_len)
      new_cursor = line_col_to_cursor(lines, current_line + 1, new_col)
      new_scroll = adjust_scroll_for_cursor(state, lines, current_line + 1)

      %{state | edit_cursor: new_cursor, detail_scroll: new_scroll}
    else
      state
    end
  end

  defp cursor_to_line_col(buffer, cursor) do
    lines = String.split(buffer, "\n")

    {line_idx, col, _} =
      Enum.reduce_while(lines, {0, cursor, 0}, fn line, {idx, remaining, _} ->
        line_len = String.length(line) + 1

        if remaining < line_len do
          {:halt, {idx, remaining, 0}}
        else
          {:cont, {idx + 1, remaining - line_len, 0}}
        end
      end)

    {min(line_idx, max(0, length(lines) - 1)), col}
  end

  defp line_col_to_cursor(lines, target_line, col) do
    lines
    |> Enum.take(target_line)
    |> Enum.reduce(0, fn line, acc -> acc + String.length(line) + 1 end)
    |> Kernel.+(col)
  end

  defp adjust_scroll_for_cursor(state, _lines, target_line) do
    visible_lines = 10
    current_scroll = state.detail_scroll

    cond do
      target_line < current_scroll ->
        target_line

      target_line >= current_scroll + visible_lines ->
        max(0, target_line - visible_lines + 1)

      true ->
        current_scroll
    end
  end

  @doc """
  Get the changes made in edit mode.
  """
  def get_edit_changes(%State{edit_field: field, edit_buffer: buffer}) do
    %{field => parse_field_value(field, buffer)}
  end

  @doc """
  Enter input mode with a prompt.
  """
  def enter_input_mode(%State{} = state, input_mode, prompt) do
    %{
      state
      | mode: :input,
        input_mode: input_mode,
        input_prompt: prompt,
        input_buffer: "",
        input_cursor: 0
    }
  end

  @doc """
  Exit input mode.
  """
  def exit_input_mode(%State{} = state) do
    %{
      state
      | mode: :normal,
        input_mode: nil,
        input_prompt: nil,
        input_buffer: nil,
        input_cursor: 0
    }
  end

  @doc """
  Insert a character in input buffer.
  """
  def input_insert_char(%State{input_buffer: buffer, input_cursor: cursor} = state, char) do
    {before, after_cursor} = String.split_at(buffer, cursor)
    new_buffer = before <> char <> after_cursor
    %{state | input_buffer: new_buffer, input_cursor: cursor + String.length(char)}
  end

  @doc """
  Delete character before cursor in input buffer.
  """
  def input_delete_char(%State{input_buffer: buffer, input_cursor: cursor} = state) do
    if cursor > 0 do
      {before, after_cursor} = String.split_at(buffer, cursor)
      new_before = String.slice(before, 0, String.length(before) - 1)
      new_buffer = new_before <> after_cursor
      %{state | input_buffer: new_buffer, input_cursor: cursor - 1}
    else
      state
    end
  end

  @doc """
  Move input cursor left.
  """
  def input_move_cursor_left(%State{input_cursor: cursor} = state) do
    %{state | input_cursor: max(0, cursor - 1)}
  end

  @doc """
  Move input cursor right.
  """
  def input_move_cursor_right(%State{input_buffer: buffer, input_cursor: cursor} = state) do
    %{state | input_cursor: min(String.length(buffer), cursor + 1)}
  end

  @doc """
  Enter confirm mode with an action and message.
  """
  def enter_confirm_mode(%State{} = state, action, message) do
    %{
      state
      | mode: :confirm,
        confirm_action: action,
        confirm_message: message
    }
  end

  @doc """
  Exit confirm mode.
  """
  def exit_confirm_mode(%State{} = state) do
    %{
      state
      | mode: :normal,
        confirm_action: nil,
        confirm_message: nil
    }
  end

  defp get_current_item(%State{detail_content: :research} = state) do
    State.current_research_file(state)
  end

  defp get_current_item(state) do
    State.current_ticket(state)
  end

  defp get_field_value(nil, _field), do: ""
  defp get_field_value(item, :title), do: item.title || ""
  defp get_field_value(item, :description), do: item.description || ""
  defp get_field_value(item, :status), do: to_string(item.status)
  defp get_field_value(item, :type), do: to_string(item.type)
  defp get_field_value(item, :priority), do: to_string(item.priority)

  defp get_field_value(item, :estimate),
    do: if(Map.get(item, :estimate), do: to_string(item.estimate), else: "")

  defp get_field_value(item, :labels) do
    case Map.get(item, :labels) do
      nil -> ""
      labels -> Enum.join(labels, ", ")
    end
  end

  defp get_field_value(item, :acceptance_criteria) do
    case Map.get(item, :acceptance_criteria) do
      nil -> ""
      criteria -> Enum.join(criteria, "\n")
    end
  end

  defp get_field_value(item, :implementation_notes) do
    Map.get(item, :implementation_notes) || ""
  end

  defp get_field_value(_, _), do: ""

  defp parse_field_value(:labels, value), do: String.split(value, ~r/,\s*/, trim: true)

  defp parse_field_value(:acceptance_criteria, value) do
    value
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end
  defp parse_field_value(:estimate, ""), do: nil

  defp parse_field_value(:estimate, value) do
    case Integer.parse(value) do
      {n, _} when n > 0 -> n
      _ -> nil
    end
  end

  defp parse_field_value(:type, value) do
    case value do
      "feature" -> :feature
      "enhancement" -> :enhancement
      "bugfix" -> :bugfix
      "chore" -> :chore
      "docs" -> :docs
      "test" -> :test
      _ -> :feature
    end
  end

  defp parse_field_value(:priority, value) do
    case value do
      "urgent" -> :urgent
      "high" -> :high
      "medium" -> :medium
      "low" -> :low
      "none" -> :none
      _ -> :medium
    end
  end

  defp parse_field_value(:status, value) do
    case value do
      "pending" -> :pending
      "in_progress" -> :in_progress
      "completed" -> :completed
      _ -> :pending
    end
  end

  defp parse_field_value(_, value), do: value
end
