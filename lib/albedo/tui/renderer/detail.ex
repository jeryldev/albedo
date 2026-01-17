defmodule Albedo.TUI.Renderer.Detail do
  @moduledoc """
  Renders the detail panel: ticket details, edit mode, and file content.
  """

  alias Albedo.TUI.{Renderer.Utils, State}

  def build_right_panel_char(panel_row, state, width, height) do
    is_active = detail_panel_active?(state)
    border_color = panel_border_color(is_active)
    title = panel_title(state.mode)

    build_panel_row(panel_row, state, width, height, is_active, border_color, title)
  end

  defp detail_panel_active?(state) do
    (state.active_panel == :detail or state.mode == :edit) and state.mode != :modal
  end

  defp panel_border_color(true), do: Utils.colors().kanagawa_orange
  defp panel_border_color(false), do: Utils.colors().white

  defp panel_title(:edit), do: " Edit Ticket "
  defp panel_title(_), do: " [4] Detail "

  defp build_panel_row(row, _state, width, height, _is_active, _border_color, _title)
       when row <= 0 or row > height do
    String.duplicate(" ", width)
  end

  defp build_panel_row(1, _state, width, _height, is_active, border_color, title) do
    Utils.build_top_border(title, width, border_color, is_active)
  end

  defp build_panel_row(row, _state, width, height, is_active, border_color, _title)
       when row == height do
    Utils.build_bottom_border(width, border_color, is_active)
  end

  defp build_panel_row(row, state, width, height, is_active, border_color, _title) do
    colors = Utils.colors()
    border_chars = Utils.border_chars(is_active)
    content_row = row - 2
    content = build_detail_content(content_row, state, width - 2, height - 2)

    border_color <>
      border_chars.vertical <>
      colors.reset <> content <> border_color <> border_chars.vertical <> colors.reset
  end

  defp build_detail_content(row, state, width, height) do
    colors = Utils.colors()

    cond do
      state.data == nil ->
        if row == 0 do
          colors.dim <> String.pad_trailing("Select a project", width) <> colors.reset
        else
          String.duplicate(" ", width)
        end

      state.mode == :edit ->
        build_edit_content_line(row, state, width, height)

      state.active_panel == :research ->
        build_research_file_content_line(row, state, width, height)

      state.active_panel == :detail and state.detail_content == :research ->
        build_research_file_content_line(row, state, width, height)

      true ->
        build_view_content_line(row, state, width, height)
    end
  end

  defp build_edit_content_line(row, state, width, height) do
    item = get_current_item(state)

    case item do
      nil -> String.duplicate(" ", width)
      _ -> build_edit_row(row, state, item, width, height)
    end
  end

  defp get_current_item(%{detail_content: :research} = state) do
    State.current_research_file(state)
  end

  defp get_current_item(state) do
    State.current_ticket(state)
  end

  defp build_edit_row(row, %{detail_content: :research} = state, file, width, height) do
    build_research_edit_row(row, state, file, width, height)
  end

  defp build_edit_row(row, state, ticket, width, height) do
    build_ticket_edit_row(row, state, ticket, width, height)
  end

  defp build_research_edit_row(row, state, file, width, height) do
    colors = Utils.colors()
    content_width = width - 8
    lines = build_research_edit_lines(file, state, content_width)
    scroll = state.detail_scroll

    cond do
      row == height - 1 ->
        help =
          if state.edit_field == :title,
            do: "Tab:next field  Enter:save  Esc:cancel",
            else: "Tab:next  Ctrl+S:save  Esc:cancel  ↑↓:lines  Enter:newline"

        colors.dim <> String.pad_trailing(help, width) <> colors.reset

      true ->
        visible_line = Enum.at(lines, row + scroll)

        if visible_line do
          render_edit_line_to_string(visible_line, state, width)
        else
          String.duplicate(" ", width)
        end
    end
  end

  defp build_research_edit_lines(file, state, width) do
    []
    |> add_research_header_lines(file, state)
    |> add_research_description_lines(file, state, width)
  end

  defp add_research_header_lines(lines, file, state) do
    is_active = state.edit_field == :title
    title = if is_active, do: state.edit_buffer || "", else: file.title || file.filename
    header_text = title

    lines ++ [{:edit_header, header_text, :title, is_active}, {:blank}]
  end

  defp add_research_description_lines(lines, file, state, width) do
    is_active = state.edit_field == :description
    content = if is_active, do: state.edit_buffer || "", else: file.description || ""

    section_header = [{:edit_section, "Description", :description, is_active}]

    text_lines =
      content
      |> String.split("\n")
      |> Enum.with_index()
      |> Enum.flat_map(fn {line, line_idx} ->
        wrapped = Utils.wrap_text(line, width - 2)

        if wrapped == [] do
          [{:edit_text, "", :description, is_active, line_idx, 0}]
        else
          wrapped
          |> Enum.with_index()
          |> Enum.map(fn {wrapped_line, wrap_idx} ->
            {:edit_text, wrapped_line, :description, is_active, line_idx, wrap_idx}
          end)
        end
      end)

    text_lines =
      if text_lines == [] do
        [{:edit_text, "", :description, is_active, 0, 0}]
      else
        text_lines
      end

    lines ++ section_header ++ text_lines
  end

  defp find_cursor_position(lines, cursor) do
    {line_idx, pos_in_line, _} =
      Enum.reduce_while(lines, {0, cursor, 0}, fn line, {idx, remaining, _} ->
        line_len = String.length(line) + 1

        if remaining < line_len do
          {:halt, {idx, remaining, 0}}
        else
          {:cont, {idx + 1, remaining - line_len, 0}}
        end
      end)

    {min(line_idx, max(0, length(lines) - 1)), pos_in_line}
  end

  @multiline_fields [:description, :acceptance_criteria, :implementation_notes]

  defp build_ticket_edit_row(row, state, ticket, width, height) do
    colors = Utils.colors()
    content_width = width - 8
    lines = build_ticket_edit_lines(ticket, state, content_width)
    scroll = state.detail_scroll

    cond do
      row == height - 1 ->
        help = build_edit_help_text(state.edit_field)
        colors.dim <> String.pad_trailing(help, width) <> colors.reset

      true ->
        visible_line = Enum.at(lines, row + scroll)

        if visible_line do
          render_edit_line_to_string(visible_line, state, width)
        else
          String.duplicate(" ", width)
        end
    end
  end

  defp build_ticket_edit_lines(ticket, state, width) do
    []
    |> add_edit_header_lines(ticket, state)
    |> add_edit_metadata_lines(ticket, state, width)
    |> add_edit_description_lines(ticket, state, width)
    |> add_edit_acceptance_criteria_lines(ticket, state, width)
    |> add_edit_implementation_notes_lines(ticket, state, width)
  end

  defp add_edit_header_lines(lines, ticket, state) do
    is_active = state.edit_field == :title
    title = if is_active, do: state.edit_buffer || "", else: ticket.title || "(untitled)"
    header_text = "##{ticket.id}: #{title}"

    lines ++ [{:edit_header, header_text, :title, is_active}, {:blank}]
  end

  defp add_edit_metadata_lines(lines, ticket, state, _width) do
    lines
    |> add_edit_field_line(:status, ticket, state)
    |> add_edit_field_line(:type, ticket, state)
    |> add_edit_field_line(:priority, ticket, state)
    |> add_edit_field_line(:estimate, ticket, state)
    |> add_edit_field_line(:labels, ticket, state)
  end

  defp add_edit_field_line(lines, field, ticket, state) do
    is_active = state.edit_field == field
    value = if is_active, do: state.edit_buffer || "", else: Utils.get_display_value(ticket, field)
    color = field_value_color(field, ticket)

    lines ++ [{:edit_field, field, value, color, is_active}]
  end

  defp field_value_color(:status, ticket), do: Utils.status_color(ticket.status)
  defp field_value_color(:priority, ticket), do: Utils.priority_color(ticket.priority)
  defp field_value_color(:labels, _ticket), do: Utils.colors().magenta
  defp field_value_color(_, _), do: ""

  defp add_edit_description_lines(lines, %{description: nil}, state, width) do
    add_edit_section_lines(lines, :description, "", state, width)
  end

  defp add_edit_description_lines(lines, %{description: ""}, state, width) do
    add_edit_section_lines(lines, :description, "", state, width)
  end

  defp add_edit_description_lines(lines, ticket, state, width) do
    add_edit_section_lines(lines, :description, ticket.description, state, width)
  end

  defp add_edit_acceptance_criteria_lines(lines, %{acceptance_criteria: []}, state, width) do
    add_edit_section_lines(lines, :acceptance_criteria, "", state, width)
  end

  defp add_edit_acceptance_criteria_lines(lines, ticket, state, width) do
    content = Enum.join(ticket.acceptance_criteria, "\n")
    add_edit_section_lines(lines, :acceptance_criteria, content, state, width)
  end

  defp add_edit_implementation_notes_lines(lines, %{implementation_notes: nil}, state, width) do
    add_edit_section_lines(lines, :implementation_notes, "", state, width)
  end

  defp add_edit_implementation_notes_lines(lines, %{implementation_notes: ""}, state, width) do
    add_edit_section_lines(lines, :implementation_notes, "", state, width)
  end

  defp add_edit_implementation_notes_lines(lines, ticket, state, width) do
    add_edit_section_lines(lines, :implementation_notes, ticket.implementation_notes, state, width)
  end

  defp add_edit_section_lines(lines, field, content, state, width) do
    is_active = state.edit_field == field
    value = if is_active, do: state.edit_buffer || "", else: content
    section_title = Utils.field_label(field)

    section_header = [{:blank}, {:edit_section, section_title, field, is_active}]

    text_lines =
      value
      |> String.split("\n")
      |> Enum.with_index()
      |> Enum.flat_map(fn {line, line_idx} ->
        wrapped = Utils.wrap_text(line, width - 2)

        if wrapped == [] do
          [{:edit_text, "", field, is_active, line_idx, 0}]
        else
          wrapped
          |> Enum.with_index()
          |> Enum.map(fn {wrapped_line, wrap_idx} ->
            {:edit_text, wrapped_line, field, is_active, line_idx, wrap_idx}
          end)
        end
      end)

    text_lines =
      if text_lines == [] do
        [{:edit_text, "", field, is_active, 0, 0}]
      else
        text_lines
      end

    lines ++ section_header ++ text_lines
  end

  defp build_edit_help_text(field) when field in @multiline_fields do
    "Tab:next  Ctrl+S:save  Esc:cancel  ↑↓:lines  Enter:newline"
  end

  defp build_edit_help_text(_field) do
    "Tab:next field  Enter:save  Esc:cancel"
  end

  defp render_edit_line_to_string({:edit_header, text, _field, is_active}, state, width) do
    colors = Utils.colors()

    if is_active do
      render_inline_edit_field(text, state.edit_cursor, width, colors.bold <> colors.green)
    else
      " " <> colors.bold <> colors.green <> Utils.pad_content(text, width - 1) <> colors.reset
    end
  end

  defp render_edit_line_to_string({:blank}, _state, width) do
    String.duplicate(" ", width)
  end

  defp render_edit_line_to_string({:edit_field, field, value, color, is_active}, state, width) do
    colors = Utils.colors()
    label = Utils.field_label(field)
    padded_label = String.pad_trailing(label <> ":", 12)
    value_width = max(0, width - 13)

    if is_active do
      prefix = " " <> colors.green <> colors.bold <> padded_label <> colors.reset
      render_inline_edit_after_prefix(value, state.edit_cursor, value_width, prefix, 13)
    else
      sliced_value = String.slice(value, 0, value_width)

      " " <>
        colors.dim <>
        padded_label <>
        colors.reset <> color <> String.pad_trailing(sliced_value, value_width) <> colors.reset
    end
  end

  defp render_edit_line_to_string({:edit_section, title, _field, is_active}, _state, width) do
    colors = Utils.colors()

    if is_active do
      " " <>
        colors.green <>
        colors.bold <> "▸ " <> Utils.pad_content(title, width - 3) <> colors.reset
    else
      " " <> colors.green <> colors.bold <> Utils.pad_content(title, width - 1) <> colors.reset
    end
  end

  defp render_edit_line_to_string(
         {:edit_text, text, _field, is_active, line_idx, wrap_idx},
         state,
         width
       ) do
    colors = Utils.colors()

    if is_active and wrap_idx == 0 do
      cursor = state.edit_cursor
      buffer = state.edit_buffer || ""
      lines = String.split(buffer, "\n")
      {cursor_line, cursor_in_line} = find_cursor_position(lines, cursor)

      if cursor_line == line_idx do
        render_text_line_with_cursor(text, cursor_in_line, width)
      else
        if is_active do
          " " <> colors.dim <> Utils.pad_content(text, width - 1) <> colors.reset
        else
          " " <> Utils.pad_content(text, width - 1)
        end
      end
    else
      if is_active do
        colors = Utils.colors()
        " " <> colors.dim <> Utils.pad_content(text, width - 1) <> colors.reset
      else
        " " <> Utils.pad_content(text, width - 1)
      end
    end
  end

  defp render_edit_line_to_string(line, _state, width) do
    render_detail_line_to_string(line, width)
  end

  defp render_inline_edit_field(value, cursor, width, prefix_color) do
    colors = Utils.colors()
    cursor = min(cursor, String.length(value))
    {before, after_cursor} = String.split_at(value, cursor)

    cursor_char = if after_cursor == "", do: " ", else: String.first(after_cursor)

    after_char =
      if String.length(after_cursor) > 1, do: String.slice(after_cursor, 1..-1//1), else: ""

    content =
      " " <>
        prefix_color <>
        before <> colors.reset <> colors.reverse <> cursor_char <> colors.reset <> after_char

    used = 1 + String.length(before) + 1 + String.length(after_char)
    padding = max(0, width - used)

    content <> String.duplicate(" ", padding)
  end

  defp render_inline_edit_after_prefix(value, cursor, value_width, prefix, prefix_len) do
    colors = Utils.colors()
    cursor = min(cursor, String.length(value))
    {before, after_cursor} = String.split_at(value, cursor)

    max_visible = value_width
    visible_before = String.slice(before, -max(0, max_visible - 1), max_visible - 1)
    cursor_char = if after_cursor == "", do: " ", else: String.first(after_cursor)

    after_char =
      if String.length(after_cursor) > 1, do: String.slice(after_cursor, 1..-1//1), else: ""

    remaining = max_visible - String.length(visible_before) - 1
    visible_after = String.slice(after_char, 0, max(0, remaining))

    content =
      prefix <>
        visible_before <>
        colors.reverse <> cursor_char <> colors.reset <> visible_after

    used = prefix_len + String.length(visible_before) + 1 + String.length(visible_after)
    padding = max(0, prefix_len + value_width - used)

    content <> String.duplicate(" ", padding)
  end

  defp render_text_line_with_cursor(line, cursor_in_line, width) do
    colors = Utils.colors()
    cursor_pos = min(cursor_in_line, String.length(line))
    {before, after_cursor} = String.split_at(line, cursor_pos)

    cursor_char = if after_cursor == "", do: " ", else: String.first(after_cursor)

    after_char =
      if String.length(after_cursor) > 1, do: String.slice(after_cursor, 1..-1//1), else: ""

    content = " " <> before <> colors.reverse <> cursor_char <> colors.reset <> after_char
    used = 1 + String.length(before) + 1 + String.length(after_char)
    padding = max(0, width - used)

    content <> String.duplicate(" ", padding)
  end

  defp build_view_content_line(row, state, width, _height) do
    colors = Utils.colors()
    ticket = State.current_ticket(state)

    if ticket == nil do
      if row == 0 do
        colors.dim <> String.pad_trailing("No ticket selected", width) <> colors.reset
      else
        String.duplicate(" ", width)
      end
    else
      lines = build_ticket_lines(ticket, width - 8)
      scroll = state.detail_scroll

      visible_line = Enum.at(lines, row + scroll)

      if visible_line do
        render_detail_line_to_string(visible_line, width)
      else
        String.duplicate(" ", width)
      end
    end
  end

  defp build_research_file_content_line(row, state, width, _height) do
    colors = Utils.colors()
    file = State.current_research_file(state)

    if file == nil do
      if row == 0 do
        colors.dim <> String.pad_trailing("No file selected", width) <> colors.reset
      else
        String.duplicate(" ", width)
      end
    else
      lines = build_file_content_lines(file, state.project_dir, width - 8)
      scroll = state.detail_scroll

      visible_line = Enum.at(lines, row + scroll)

      if visible_line do
        render_file_line_to_string(visible_line, width)
      else
        String.duplicate(" ", width)
      end
    end
  end

  defp build_file_content_lines(_file, nil, _width) do
    [{:error, "No project loaded"}]
  end

  defp build_file_content_lines(file, project_dir, width) do
    file_path = Path.join(project_dir, file.filename)

    case File.read(file_path) do
      {:ok, content} ->
        title = file.title || file.filename
        header_lines = [{:header, title}, {:blank}]

        content_lines =
          content
          |> String.split("\n")
          |> Enum.flat_map(&parse_file_line(&1, file.file_type, width))

        header_lines ++ content_lines

      {:error, reason} ->
        [
          {:header, file.title || file.filename},
          {:blank},
          {:error, "Error reading file: #{inspect(reason)}"}
        ]
    end
  end

  defp parse_file_line(line, :markdown, width) do
    cond do
      String.starts_with?(line, "# ") ->
        text = String.trim_leading(line, "# ")
        Utils.wrap_text(text, width) |> Enum.map(&{:md_h1, &1})

      String.starts_with?(line, "## ") ->
        text = String.trim_leading(line, "## ")
        Utils.wrap_text(text, width) |> Enum.map(&{:md_h2, &1})

      String.starts_with?(line, "### ") ->
        text = String.trim_leading(line, "### ")
        Utils.wrap_text(text, width) |> Enum.map(&{:md_h3, &1})

      String.starts_with?(line, "- ") or String.starts_with?(line, "* ") ->
        Utils.wrap_text(line, width) |> Enum.map(&{:md_list, &1})

      String.starts_with?(line, "```") ->
        [{:md_code_fence, String.slice(line, 0, width)}]

      line == "" ->
        [{:blank}]

      true ->
        Utils.wrap_text(line, width) |> Enum.map(&{:text, &1})
    end
  end

  defp parse_file_line(line, :json, width) do
    Utils.wrap_text(line, width) |> Enum.map(&{:json_line, &1})
  end

  defp parse_file_line(line, _type, width) do
    Utils.wrap_text(line, width) |> Enum.map(&{:text, &1})
  end

  defp render_file_line_to_string({:header, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.bold <> colors.green <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:blank}, width) do
    String.duplicate(" ", width)
  end

  defp render_file_line_to_string({:section, title}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.green <> colors.bold <> Utils.pad_content(title, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:md_h1, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.bold <> colors.green <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:md_h2, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.bold <> colors.yellow <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:md_h3, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.bold <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:md_list, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.green <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:md_code_fence, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.dim <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:json_line, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.dim <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_file_line_to_string({:text, text}, width) do
    content_width = width - 1
    " " <> Utils.pad_content(text, content_width)
  end

  defp render_file_line_to_string({:error, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.red <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_detail_line_to_string({:header, text}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.bold <> colors.green <> Utils.pad_content(text, content_width) <> colors.reset
  end

  defp render_detail_line_to_string({:blank}, width) do
    String.duplicate(" ", width)
  end

  defp render_detail_line_to_string({:section, title}, width) do
    colors = Utils.colors()
    content_width = width - 1
    " " <> colors.green <> colors.bold <> Utils.pad_content(title, content_width) <> colors.reset
  end

  defp render_detail_line_to_string({:subsection, title}, width) do
    colors = Utils.colors()
    content_width = width - 3
    "   " <> colors.dim <> Utils.pad_content(title, content_width) <> colors.reset
  end

  defp render_detail_line_to_string({:field, label, value, color}, width) do
    colors = Utils.colors()
    padded_label = String.pad_trailing(label <> ":", 12)
    value_width = max(0, width - 13)
    sliced_value = String.slice(value, 0, value_width)

    " " <>
      colors.dim <>
      padded_label <>
      colors.reset <> color <> String.pad_trailing(sliced_value, value_width) <> colors.reset
  end

  defp render_detail_line_to_string({:text, text}, width) do
    content_width = width - 1
    " " <> Utils.pad_content(text, content_width)
  end

  defp render_detail_line_to_string({:file, path, color}, width) do
    colors = Utils.colors()
    path_width = max(0, width - 5)
    "     " <> color <> Utils.pad_content(path, path_width) <> colors.reset
  end

  defp build_ticket_lines(ticket, width) do
    []
    |> add_header_lines(ticket)
    |> add_metadata_lines(ticket)
    |> add_description_lines(ticket, width)
    |> add_acceptance_criteria_lines(ticket, width)
    |> add_implementation_notes_lines(ticket, width)
    |> add_files_lines(ticket)
    |> add_dependencies_lines(ticket)
  end

  defp add_header_lines(lines, ticket) do
    title = ticket.title || "(untitled)"
    lines ++ [{:header, "##{ticket.id}: #{title}"}, {:blank}]
  end

  defp add_metadata_lines(lines, ticket) do
    lines
    |> then(
      &(&1 ++ [{:field, "Status", to_string(ticket.status), Utils.status_color(ticket.status)}])
    )
    |> then(&(&1 ++ [{:field, "Type", to_string(ticket.type), ""}]))
    |> then(
      &(&1 ++
          [
            {:field, "Priority", to_string(ticket.priority),
             Utils.priority_color(ticket.priority)}
          ])
    )
    |> maybe_add_points(ticket)
    |> maybe_add_labels(ticket)
  end

  defp maybe_add_points(lines, %{estimate: nil}), do: lines

  defp maybe_add_points(lines, ticket) do
    lines ++ [{:field, "Points", to_string(ticket.estimate), ""}]
  end

  defp maybe_add_labels(lines, %{labels: []}), do: lines

  defp maybe_add_labels(lines, ticket) do
    colors = Utils.colors()
    lines ++ [{:field, "Labels", Enum.join(ticket.labels, ", "), colors.magenta}]
  end

  defp add_description_lines(lines, %{description: nil}, _width), do: lines
  defp add_description_lines(lines, %{description: ""}, _width), do: lines

  defp add_description_lines(lines, ticket, width) do
    wrapped = Utils.wrap_text(ticket.description, width - 2)
    text_lines = Enum.map(wrapped, &{:text, &1})
    lines ++ [{:blank}, {:section, "Description"}] ++ text_lines
  end

  defp add_acceptance_criteria_lines(lines, %{acceptance_criteria: []}, _width), do: lines

  defp add_acceptance_criteria_lines(lines, ticket, width) do
    criteria_lines =
      ticket.acceptance_criteria
      |> Enum.with_index(1)
      |> Enum.flat_map(fn {criterion, idx} ->
        wrapped = Utils.wrap_text("#{idx}. #{criterion}", width - 2)
        Enum.map(wrapped, &{:text, &1})
      end)

    lines ++ [{:blank}, {:section, "Acceptance Criteria"}] ++ criteria_lines
  end

  defp add_implementation_notes_lines(lines, %{implementation_notes: nil}, _width), do: lines
  defp add_implementation_notes_lines(lines, %{implementation_notes: ""}, _width), do: lines

  defp add_implementation_notes_lines(lines, ticket, width) do
    wrapped = Utils.wrap_text(ticket.implementation_notes, width - 2)
    text_lines = Enum.map(wrapped, &{:text, &1})
    lines ++ [{:blank}, {:section, "Implementation Notes"}] ++ text_lines
  end

  defp add_files_lines(lines, ticket) do
    colors = Utils.colors()
    has_create = ticket.files.create != []
    has_modify = ticket.files.modify != []

    if has_create or has_modify do
      lines
      |> then(&(&1 ++ [{:blank}, {:section, "Files"}]))
      |> maybe_add_create_files(ticket.files.create, colors)
      |> maybe_add_modify_files(ticket.files.modify, colors)
    else
      lines
    end
  end

  defp maybe_add_create_files(lines, [], _colors), do: lines

  defp maybe_add_create_files(lines, files, colors) do
    file_lines = Enum.map(files, &{:file, &1, colors.green})
    lines ++ [{:subsection, "Create:"}] ++ file_lines
  end

  defp maybe_add_modify_files(lines, [], _colors), do: lines

  defp maybe_add_modify_files(lines, files, colors) do
    file_lines = Enum.map(files, &{:file, &1, colors.yellow})
    lines ++ [{:subsection, "Modify:"}] ++ file_lines
  end

  defp add_dependencies_lines(lines, ticket) do
    has_blocked_by = ticket.dependencies.blocked_by != []
    has_blocks = ticket.dependencies.blocks != []

    if has_blocked_by or has_blocks do
      lines
      |> then(&(&1 ++ [{:blank}, {:section, "Dependencies"}]))
      |> maybe_add_blocked_by(ticket.dependencies.blocked_by)
      |> maybe_add_blocks(ticket.dependencies.blocks)
    else
      lines
    end
  end

  defp maybe_add_blocked_by(lines, []), do: lines

  defp maybe_add_blocked_by(lines, blocked_by) do
    colors = Utils.colors()
    blocked = Enum.join(blocked_by, ", ")
    lines ++ [{:field, "Blocked by", blocked, colors.red}]
  end

  defp maybe_add_blocks(lines, []), do: lines

  defp maybe_add_blocks(lines, blocks_list) do
    colors = Utils.colors()
    blocks = Enum.join(blocks_list, ", ")
    lines ++ [{:field, "Blocks", blocks, colors.yellow}]
  end
end
