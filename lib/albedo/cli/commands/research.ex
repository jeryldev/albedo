defmodule Albedo.CLI.Commands.Research do
  @moduledoc """
  CLI commands for research file management.
  Handles list, show, create, edit, delete, and sync operations.
  """

  alias Albedo.CLI.Output
  alias Albedo.{Config, Research}

  @spec dispatch(list(String.t()), keyword()) :: :ok | no_return()
  def dispatch([], opts) do
    if opts[:help], do: help(), else: dispatch(["list"], opts)
  end

  def dispatch(["help" | _], _opts), do: help()

  def dispatch(["list" | _], opts) do
    Output.print_header()
    project_dir = resolve_project_dir(opts)

    with {:ok, data} <- load_research_data(project_dir) do
      files = Research.list(data, Keyword.take(opts, [:type]))
      print_research_list(data, files)
    end
  end

  def dispatch(["show", id | _], opts) do
    Output.print_header()
    project_dir = resolve_project_dir(opts)

    with {:ok, data} <- load_research_data(project_dir),
         {:ok, file} <- fetch_research_file(data, id),
         {:ok, content} <- Research.read_file_content(project_dir, file) do
      display_research_file(file, content, opts)
    end
  end

  def dispatch(["create" | rest], opts) do
    title = opts[:title] || List.first(rest)
    create_research_file(title, opts)
  end

  def dispatch(["edit", id | _], opts) do
    edit_research_file(id, opts)
  end

  def dispatch(["delete" | ids], opts) do
    delete_research_files(ids, opts)
  end

  def dispatch(["sync" | _], opts) do
    sync_research_files(opts)
  end

  def dispatch([unknown | _], _opts) do
    Output.print_error("Unknown research subcommand: #{unknown}")
    IO.puts("")
    help()
    halt_with_error(1)
  end

  def help do
    Owl.IO.puts([
      Owl.Data.tag("albedo research", :cyan),
      " - Manage research files\n\n",
      Owl.Data.tag("USAGE:", :yellow),
      "\n    albedo research [subcommand] [options]\n\n",
      Owl.Data.tag("SUBCOMMANDS:", :yellow),
      """

          list                    List all research files (default)
          show <id>               Show research file content
          create <title>          Create a new research file
          edit <id>               Edit research file properties
          delete <id> [ids...]    Delete research file(s)
          sync                    Sync with files on disk
          help                    Show this help message

      """,
      Owl.Data.tag("OPTIONS:", :yellow),
      """

          --project <id>          Target a specific project (default: latest)
          --type <type>           Filter by type: markdown, json, text
          --json                  Output in JSON format (for show)
          --yes                   Skip confirmation (for delete)
          --help                  Show this help message

      """,
      Owl.Data.tag("CREATE OPTIONS:", :yellow),
      """

          --title <title>             File title (required)
          --type <type>               File type: markdown (default), json, text
          --description <text>        Initial description/content

      """,
      Owl.Data.tag("EDIT OPTIONS:", :yellow),
      """

          --title <title>             Update title
          --description <text>        Update description (writes to disk)

      """,
      Owl.Data.tag("EXAMPLES:", :yellow),
      """

          # List research files
          albedo research                           # From latest project
          albedo research --project auth-feature    # From specific project
          albedo research --type markdown           # Filter by type

          # Show file content
          albedo research show 1
          albedo research show 1 --json

          # Create files
          albedo research create "Domain Research"
          albedo research create "API Notes" --type json

          # Edit files
          albedo research edit 1 --title "New Title"

          # Delete files
          albedo research delete 1
          albedo research delete 1 2 3 --yes

          # Sync with disk
          albedo research sync                      # Discover new files

      """,
      Owl.Data.tag("FILE TYPES:", :yellow),
      """

          markdown      Markdown files (.md) - default
          json          JSON files (.json) - for metadata
      """
    ])
  end

  defp print_research_list(data, files) do
    project_id = data.project_id

    IO.puts("")
    IO.puts(Owl.Data.to_chardata(Owl.Data.tag("Project: #{project_id}", :cyan)))
    print_separator()

    if files == [] do
      IO.puts("  No research files found")
      IO.puts("")
      IO.puts("  Create one with: albedo research create \"Title\"")
    else
      IO.puts("")
      IO.puts("  #  Type      Title")
      IO.puts("  ─  ────      ─────")

      Enum.each(files, fn file ->
        type_str = file.file_type |> to_string() |> String.pad_trailing(8)
        id_str = String.pad_leading(file.id, 3)
        IO.puts("  #{id_str}  #{type_str}  #{file.title}")
      end)
    end

    print_separator()
    IO.puts("Total: #{length(files)} file(s)")
    IO.puts("")
  end

  defp display_research_file(file, content, opts) do
    if opts[:json] do
      file
      |> Research.ResearchFile.to_json()
      |> Map.put("content", content)
      |> Jason.encode!(pretty: true)
      |> IO.puts()
    else
      print_research_detail(file, content)
    end
  end

  defp print_research_detail(file, content) do
    IO.puts("")
    IO.puts(Owl.Data.to_chardata(Owl.Data.tag("Research File ##{file.id}: #{file.title}", :cyan)))
    print_separator()
    IO.puts("")
    IO.puts("Filename:   #{file.filename}")
    IO.puts("Type:       #{file.file_type}")
    IO.puts("Created:    #{format_datetime(file.timestamps.created_at)}")
    IO.puts("Updated:    #{format_datetime(file.timestamps.updated_at)}")
    IO.puts("")
    print_separator()
    IO.puts("Content:")
    print_separator()
    IO.puts("")
    IO.puts(content)
    IO.puts("")
  end

  defp create_research_file(nil, _opts) do
    Output.print_error("Title is required")

    IO.puts(~S"""

    Usage:
      albedo research create "Title here"
      albedo research create --title "Title here"
      albedo research create "Title" --type json

    Options:
      --title           File title (required)
      --type            Type: markdown (default), json, text
      --description     Initial description/content
    """)

    halt_with_error(1)
  end

  defp create_research_file(title, opts) do
    project_dir = resolve_project_dir(opts)
    file_type = parse_file_type(opts[:type])

    attrs = %{
      title: title,
      file_type: file_type,
      description: opts[:description]
    }

    with {:ok, data} <- load_research_data(project_dir),
         {:ok, updated_data, file} <- Research.create_file(project_dir, data, attrs),
         :ok <- save_research_data(project_dir, updated_data) do
      Output.print_success("Created research file ##{file.id}: #{file.title}")
      IO.puts("  Filename: #{file.filename}")
      IO.puts("  Path: #{Path.join(project_dir, file.filename)}")
    end
  end

  defp edit_research_file(id, opts) do
    changes = build_edit_changes(opts)

    if changes == %{} do
      print_edit_usage()
      halt_with_error(1)
    end

    project_dir = resolve_project_dir(opts)

    with {:ok, data} <- load_research_data(project_dir) do
      case Research.update_file(project_dir, data, id, changes) do
        {:ok, updated_data, file} ->
          :ok = save_research_data(project_dir, updated_data)
          Output.print_success("Updated research file ##{id}: #{file.title}")
          print_edit_changes(changes)

        {:error, :not_found} ->
          Output.print_error("Research file ##{id} not found")
          halt_with_error(1)

        {:error, reason} ->
          Output.print_error("Failed to update file: #{inspect(reason)}")
          halt_with_error(1)
      end
    end
  end

  defp build_edit_changes(opts) do
    %{
      title: opts[:title],
      description: opts[:description]
    }
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Map.new()
  end

  defp print_edit_usage do
    IO.puts("""

    Usage:
      albedo research edit <id> --title "New Title"
      albedo research edit <id> --description "New description"

    Options:
      --title           Update title
      --description     Update description (writes to disk)
    """)
  end

  defp print_edit_changes(changes) do
    Enum.each(changes, fn {key, value} ->
      display_value =
        if String.length(value) > 50, do: "#{String.slice(value, 0, 50)}...", else: value

      IO.puts("  #{key}: #{display_value}")
    end)
  end

  defp delete_research_files([], _opts) do
    Output.print_error("No file ID specified")

    IO.puts("""

    Usage:
      albedo research delete <id>            Delete a file (with confirmation)
      albedo research delete <id> --yes      Delete without confirmation
      albedo research delete 1 2 3           Delete multiple files
    """)

    halt_with_error(1)
  end

  defp delete_research_files(ids, opts) do
    project_dir = resolve_project_dir(opts)
    skip_confirm = opts[:yes] == true

    with {:ok, data} <- load_research_data(project_dir) do
      files_to_delete = find_files_to_delete(data, ids)
      validate_files_found(files_to_delete)

      if confirm_deletion(files_to_delete, skip_confirm) do
        execute_deletion(data, ids, project_dir)
      else
        IO.puts("Cancelled")
      end
    end
  end

  defp find_files_to_delete(data, ids) do
    ids
    |> Enum.map(&Research.get(data, &1))
    |> Enum.reject(&is_nil/1)
  end

  defp validate_files_found([]) do
    Output.print_error("No matching files found")
    halt_with_error(1)
  end

  defp validate_files_found(_files), do: :ok

  defp confirm_deletion(_files, true), do: true

  defp confirm_deletion(files, false) do
    IO.puts("About to delete #{length(files)} file(s):")
    Enum.each(files, fn f -> IO.puts("  ##{f.id}: #{f.title} (#{f.filename})") end)
    IO.puts("")
    response = safe_gets("Are you sure? [y/N] ") |> String.downcase()
    response in ["y", "yes"]
  end

  defp execute_deletion(data, ids, project_dir) do
    {final_data, deleted_count} =
      Enum.reduce(ids, {data, 0}, fn id, {acc_data, count} ->
        case Research.delete_file(project_dir, acc_data, id) do
          {:ok, updated_data, _file} -> {updated_data, count + 1}
          {:error, :not_found} -> {acc_data, count}
          {:error, _reason} -> {acc_data, count}
        end
      end)

    :ok = save_research_data(project_dir, final_data)
    Output.print_success("Deleted #{deleted_count} file(s)")
  end

  defp sync_research_files(opts) do
    Output.print_header()
    project_dir = resolve_project_dir(opts)

    with {:ok, data} <- load_research_data(project_dir) do
      old_count = length(data.files)
      synced_data = Research.sync_with_disk(project_dir, data)
      new_count = length(synced_data.files)

      :ok = save_research_data(project_dir, synced_data)

      added = new_count - old_count

      if added > 0 do
        Output.print_success("Synced with disk: #{added} new file(s) discovered")
      else
        Output.print_info("Already in sync (#{new_count} files)")
      end

      print_research_list(synced_data, synced_data.files)
    end
  end

  defp load_research_data(project_dir) do
    case Research.load(project_dir) do
      {:ok, data} ->
        {:ok, data}

      {:error, reason} ->
        Output.print_error("Failed to load research data: #{inspect(reason)}")
        halt_with_error(1)
    end
  end

  defp fetch_research_file(data, id) do
    case Research.get(data, id) do
      nil ->
        Output.print_error("Research file ##{id} not found")
        halt_with_error(1)

      file ->
        {:ok, file}
    end
  end

  defp save_research_data(project_dir, data) do
    case Research.save(project_dir, data) do
      :ok ->
        :ok

      {:error, reason} ->
        Output.print_error("Failed to save: #{inspect(reason)}")
        halt_with_error(1)
    end
  end

  defp parse_file_type(nil), do: :markdown
  defp parse_file_type("markdown"), do: :markdown
  defp parse_file_type("md"), do: :markdown
  defp parse_file_type("json"), do: :json
  defp parse_file_type(_), do: :markdown

  defp resolve_project_dir(opts) do
    case opts[:project] do
      nil ->
        config = Config.load!()
        projects_dir = Config.projects_dir(config)

        case File.ls(projects_dir) do
          {:ok, projects} when projects != [] ->
            most_recent = projects |> Enum.sort(:desc) |> List.first()
            Path.join(projects_dir, most_recent)

          _ ->
            Output.print_error("No projects found")
            halt_with_error(1)
        end

      project_id ->
        config = Config.load!()
        Path.join(Config.projects_dir(config), project_id)
    end
  end

  defp print_separator do
    IO.puts(String.duplicate("─", 50))
  end

  defp format_datetime(%DateTime{} = dt) do
    Calendar.strftime(dt, "%Y-%m-%d %H:%M:%S")
  end

  defp format_datetime(_), do: "—"

  defp safe_gets(prompt) do
    case IO.gets(prompt) do
      :eof -> ""
      {:error, _} -> ""
      result when is_binary(result) -> String.trim(result)
    end
  end

  @spec halt_with_error(non_neg_integer()) :: no_return()
  defp halt_with_error(code) do
    if Application.get_env(:albedo, :test_mode, false) do
      throw({:cli_halt, code})
    else
      System.halt(code)
    end
  end
end
