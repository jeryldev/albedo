defmodule Albedo.Research do
  @moduledoc """
  Research file management for Albedo projects.
  Handles loading, saving, and CRUD operations for research files.
  """

  alias Albedo.Research.ResearchFile

  @research_file "research.json"
  @version "1.0"

  @type research_data :: %{
          version: String.t(),
          project_id: String.t(),
          created_at: String.t(),
          updated_at: String.t(),
          files: [ResearchFile.t()]
        }

  def load(project_dir) do
    path = Path.join(project_dir, @research_file)

    case File.read(path) do
      {:ok, content} ->
        case Jason.decode(content) do
          {:ok, data} -> {:ok, from_json(data)}
          {:error, reason} -> {:error, {:json_decode, reason}}
        end

      {:error, :enoent} ->
        {:ok, new(Path.basename(project_dir))}

      {:error, reason} ->
        {:error, {:file_read, reason}}
    end
  end

  def save(project_dir, research_data) do
    path = Path.join(project_dir, @research_file)
    updated_data = %{research_data | updated_at: DateTime.utc_now() |> DateTime.to_iso8601()}
    json = research_data_to_json(updated_data)

    case Jason.encode(json, pretty: true) do
      {:ok, content} ->
        File.write(path, content)

      {:error, reason} ->
        {:error, {:json_encode, reason}}
    end
  end

  def new(project_id) do
    now = DateTime.utc_now() |> DateTime.to_iso8601()

    %{
      version: @version,
      project_id: project_id,
      created_at: now,
      updated_at: now,
      files: []
    }
  end

  def list(research_data, opts \\ []) do
    files = research_data.files
    type_filter = Keyword.get(opts, :type)

    if type_filter do
      types = parse_type_filter(type_filter)
      Enum.filter(files, &(&1.file_type in types))
    else
      files
    end
  end

  def get(research_data, id) do
    Enum.find(research_data.files, &(&1.id == to_string(id)))
  end

  def get_by_filename(research_data, filename) do
    Enum.find(research_data.files, &(&1.filename == filename))
  end

  def add(research_data, attrs) do
    next_id = compute_next_id(research_data.files)
    file = ResearchFile.new(Map.put(attrs, :id, next_id))
    updated_files = research_data.files ++ [file]

    updated_data = %{research_data | files: updated_files}

    {:ok, updated_data, file}
  end

  def edit(research_data, id, changes) do
    id_str = to_string(id)

    case Enum.find_index(research_data.files, &(&1.id == id_str)) do
      nil ->
        {:error, :not_found}

      index ->
        file = Enum.at(research_data.files, index)
        updated_file = ResearchFile.edit(file, changes)
        updated_files = List.replace_at(research_data.files, index, updated_file)

        updated_data = %{research_data | files: updated_files}

        {:ok, updated_data, updated_file}
    end
  end

  def delete(research_data, id) do
    id_str = to_string(id)

    case Enum.find_index(research_data.files, &(&1.id == id_str)) do
      nil ->
        {:error, :not_found}

      index ->
        deleted_file = Enum.at(research_data.files, index)
        updated_files = List.delete_at(research_data.files, index)

        updated_data = %{research_data | files: updated_files}

        {:ok, updated_data, deleted_file}
    end
  end

  @doc """
  Creates a research file and writes initial content to disk.
  """
  def create_file(project_dir, research_data, attrs) do
    with {:ok, updated_data, file} <- add(research_data, attrs) do
      file_path = Path.join(project_dir, file.filename)
      initial_content = generate_file_content(file)

      case File.write(file_path, initial_content) do
        :ok ->
          {:ok, updated_data, file}

        {:error, reason} ->
          {:error, {:file_write, reason}}
      end
    end
  end

  @doc """
  Updates a research file's metadata and syncs to disk.
  """
  def update_file(project_dir, research_data, id, changes) do
    with {:ok, updated_data, file} <- edit(research_data, id, changes) do
      file_path = Path.join(project_dir, file.filename)
      file_content = generate_file_content(file)

      case File.write(file_path, file_content) do
        :ok ->
          {:ok, updated_data, file}

        {:error, reason} ->
          {:error, {:file_write, reason}}
      end
    end
  end

  @doc """
  Deletes a research file from disk.
  """
  def delete_file(project_dir, research_data, id) do
    with {:ok, updated_data, file} <- delete(research_data, id) do
      file_path = Path.join(project_dir, file.filename)

      case File.rm(file_path) do
        :ok ->
          {:ok, updated_data, file}

        {:error, :enoent} ->
          {:ok, updated_data, file}

        {:error, reason} ->
          {:error, {:file_delete, reason}}
      end
    end
  end

  @doc """
  Reads the content of a research file from disk.
  """
  def read_file_content(project_dir, file) do
    file_path = Path.join(project_dir, file.filename)

    case File.read(file_path) do
      {:ok, content} -> {:ok, content}
      {:error, reason} -> {:error, {:file_read, reason}}
    end
  end

  @doc """
  Syncs research data with files on disk.
  Discovers new files and removes entries for deleted files.
  """
  def sync_with_disk(project_dir, research_data) do
    disk_files = list_disk_files(project_dir)
    tracked_filenames = Enum.map(research_data.files, & &1.filename)

    new_files =
      disk_files
      |> Enum.reject(&(&1 in tracked_filenames))
      |> Enum.map(&file_from_disk(project_dir, &1, research_data.files))

    existing_files =
      research_data.files
      |> Enum.filter(&(&1.filename in disk_files))

    updated_files = existing_files ++ new_files

    %{research_data | files: updated_files}
  end

  defp list_disk_files(project_dir) do
    case File.ls(project_dir) do
      {:ok, files} ->
        files
        |> Enum.filter(&research_file?/1)
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end

  defp research_file?(name) do
    Path.extname(name) == ".md"
  end

  defp file_from_disk(project_dir, filename, existing_files) do
    next_id = compute_next_id(existing_files)
    file_type = ResearchFile.file_type_from_extension(filename)

    file_path = Path.join(project_dir, filename)
    stat = File.stat!(file_path)
    created_at = stat.ctime |> NaiveDateTime.from_erl!() |> DateTime.from_naive!("Etc/UTC")

    {title, description} = parse_markdown_content(file_path, filename)

    %ResearchFile{
      id: next_id,
      title: title,
      description: description,
      filename: filename,
      file_type: file_type,
      timestamps: %{created_at: created_at, updated_at: created_at}
    }
  end

  defp parse_markdown_content(file_path, filename) do
    case File.read(file_path) do
      {:ok, content} ->
        parse_markdown_title_and_description(content, filename)

      {:error, _} ->
        fallback_title =
          filename |> Path.rootname() |> String.replace("_", " ") |> String.capitalize()

        {fallback_title, nil}
    end
  end

  defp parse_markdown_title_and_description(content, filename) do
    lines = String.split(content, "\n", parts: 2)

    case lines do
      [first_line | rest] ->
        title = extract_title_from_line(first_line, filename)
        description = extract_description(rest)
        {title, description}

      [] ->
        fallback_title =
          filename |> Path.rootname() |> String.replace("_", " ") |> String.capitalize()

        {fallback_title, nil}
    end
  end

  defp extract_title_from_line(line, filename) do
    case Regex.run(~r/^#\s+(.+)$/, String.trim(line)) do
      [_, title] -> String.trim(title)
      _ -> filename |> Path.rootname() |> String.replace("_", " ") |> String.capitalize()
    end
  end

  defp extract_description([rest]) when is_binary(rest) do
    description = String.trim(rest)
    if description == "", do: nil, else: description
  end

  defp extract_description(_), do: nil

  defp compute_next_id(_files) do
    Ecto.UUID.generate()
  end

  defp generate_file_content(file) do
    case file.file_type do
      :markdown -> "# #{file.title}\n\n#{file.description || ""}"
      :json -> "{}\n"
    end
  end

  defp parse_type_filter(type) when is_atom(type), do: [type]

  defp parse_type_filter(type) when is_binary(type) do
    type
    |> String.split(~r/[,\s]+/, trim: true)
    |> Enum.map(&String.to_existing_atom/1)
  end

  defp parse_type_filter(types) when is_list(types), do: types

  defp research_data_to_json(data) do
    %{
      "version" => data.version,
      "project_id" => data.project_id,
      "created_at" => data.created_at,
      "updated_at" => data.updated_at,
      "files" => Enum.map(data.files, &ResearchFile.to_json/1)
    }
  end

  defp from_json(data) do
    %{
      version: data["version"] || @version,
      project_id: data["project_id"],
      created_at: data["created_at"],
      updated_at: data["updated_at"],
      files: Enum.map(data["files"] || [], &ResearchFile.from_json/1)
    }
  end
end
