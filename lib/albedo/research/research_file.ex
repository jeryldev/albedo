defmodule Albedo.Research.ResearchFile do
  @moduledoc """
  Research file struct representing a single research document.
  Designed for CLI display and management within Albedo projects.

  Uses schemaless changeset patterns for consistent validation and casting.
  """

  alias Albedo.Changeset

  @enforce_keys [:id, :title]
  defstruct [
    :id,
    :title,
    :description,
    :filename,
    :file_type,
    :timestamps
  ]

  @type file_type :: :markdown | :json
  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          description: String.t() | nil,
          filename: String.t(),
          file_type: file_type(),
          timestamps: timestamps()
        }

  @type timestamps :: %{
          created_at: DateTime.t(),
          updated_at: DateTime.t()
        }

  @file_types [:markdown, :json]

  @file_type_mapping %{
    "markdown" => :markdown,
    "md" => :markdown,
    "json" => :json
  }

  @string_to_atom_keys %{
    "id" => :id,
    "title" => :title,
    "description" => :description,
    "filename" => :filename,
    "file_type" => :file_type,
    "timestamps" => :timestamps
  }

  @types_schema %{
    id: :string,
    title: :string,
    description: :string,
    filename: :string,
    file_type: {:enum, @file_types, @file_type_mapping}
  }

  @edit_fields [:title, :description]

  def file_types, do: @file_types

  @doc """
  Creates a new research file from attributes.
  Uses changeset for casting and validation.

  ## Examples

      iex> ResearchFile.new(%{id: "1", title: "Domain Research"})
      %ResearchFile{id: "1", title: "Domain Research", file_type: :markdown, ...}

      iex> ResearchFile.new(%{"id" => "1", "title" => "Tech Stack", "file_type" => "json"})
      %ResearchFile{id: "1", title: "Tech Stack", file_type: :json, ...}
  """
  def new(attrs) when is_map(attrs) do
    attrs = normalize_attrs(attrs)

    changeset =
      {defaults(), @types_schema}
      |> Changeset.cast(attrs, Map.keys(@types_schema))
      |> Changeset.validate_required([:id, :title])

    data = Changeset.apply_changes(changeset)
    build_research_file(data, attrs)
  end

  @doc """
  Returns a changeset for creating a new research file.
  Useful for validation before creation.
  """
  def create_changeset(attrs) when is_map(attrs) do
    attrs = normalize_attrs(attrs)

    {defaults(), @types_schema}
    |> Changeset.cast(attrs, Map.keys(@types_schema))
    |> Changeset.validate_required([:id, :title])
  end

  @doc """
  Edits a research file with the given changes.
  Uses changeset for casting and validation.

  ## Examples

      iex> file = ResearchFile.new(%{id: "1", title: "Original"})
      iex> ResearchFile.edit(file, %{title: "Updated"})
      %ResearchFile{id: "1", title: "Updated", ...}
  """
  def edit(%__MODULE__{} = file, changes) when is_map(changes) do
    changes = normalize_attrs(changes)

    current_data = file_to_data(file)

    changeset =
      {current_data, @types_schema}
      |> Changeset.cast(changes, @edit_fields)
      |> validate_non_empty_title()

    updated_data = Changeset.apply_changes(changeset)
    data_to_file(updated_data, file)
  end

  @doc """
  Returns a changeset for editing a research file.
  Useful for validation before applying changes.
  """
  def edit_changeset(%__MODULE__{} = file, changes) when is_map(changes) do
    changes = normalize_attrs(changes)

    current_data = file_to_data(file)

    {current_data, @types_schema}
    |> Changeset.cast(changes, @edit_fields)
    |> validate_non_empty_title()
  end

  @doc """
  Converts a research file struct to JSON-serializable map.
  """
  def to_json(%__MODULE__{} = file) do
    %{
      "id" => file.id,
      "title" => file.title,
      "description" => file.description,
      "filename" => file.filename,
      "file_type" => to_string(file.file_type),
      "timestamps" => timestamps_to_json(file.timestamps)
    }
  end

  @doc """
  Creates a research file struct from JSON data.
  """
  def from_json(json) when is_map(json) do
    file_type = parse_file_type(json["file_type"])

    %__MODULE__{
      id: json["id"],
      title: json["title"],
      description: json["description"],
      filename: json["filename"],
      file_type: file_type,
      timestamps: parse_timestamps(json["timestamps"])
    }
  end

  @doc """
  Generates a filename from the title.
  """
  def generate_filename(title, file_type \\ :markdown) do
    ext = file_type_to_extension(file_type)

    title
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9\s-]/, "")
    |> String.replace(~r/\s+/, "_")
    |> String.slice(0, 50)
    |> Kernel.<>(ext)
  end

  @doc """
  Determines file type from extension.
  """
  def file_type_from_extension(filename) do
    case Path.extname(filename) do
      ".md" -> :markdown
      ".json" -> :json
      _ -> :markdown
    end
  end

  defp file_type_to_extension(:markdown), do: ".md"
  defp file_type_to_extension(:json), do: ".json"
  defp file_type_to_extension(_), do: ".md"

  defp defaults do
    %{
      id: nil,
      title: nil,
      description: nil,
      filename: nil,
      file_type: :markdown
    }
  end

  defp normalize_attrs(attrs) do
    Enum.reduce(attrs, %{}, fn
      {key, value}, acc when is_binary(key) ->
        case Map.fetch(@string_to_atom_keys, key) do
          {:ok, atom_key} -> Map.put(acc, atom_key, value)
          :error -> Map.put(acc, key, value)
        end

      {key, value}, acc when is_atom(key) ->
        Map.put(acc, key, value)
    end)
  end

  defp validate_non_empty_title(%Ecto.Changeset{} = changeset) do
    case Ecto.Changeset.get_change(changeset, :title) do
      "" -> Ecto.Changeset.delete_change(changeset, :title)
      _ -> changeset
    end
  end

  defp build_research_file(data, attrs) do
    now = DateTime.utc_now()
    file_type = data.file_type || :markdown
    title = data.title || "Untitled"
    filename = data.filename || Map.get(attrs, :filename) || generate_filename(title, file_type)

    %__MODULE__{
      id: data.id,
      title: title,
      description: data.description,
      filename: filename,
      file_type: file_type,
      timestamps: %{created_at: now, updated_at: now}
    }
  end

  defp file_to_data(%__MODULE__{} = file) do
    %{
      id: file.id,
      title: file.title,
      description: file.description,
      filename: file.filename,
      file_type: file.file_type
    }
  end

  defp data_to_file(data, original_file) do
    now = DateTime.utc_now()

    %__MODULE__{
      id: data.id,
      title: data.title,
      description: data.description,
      filename: original_file.filename,
      file_type: original_file.file_type,
      timestamps: %{original_file.timestamps | updated_at: now}
    }
  end

  defp parse_file_type(nil), do: :markdown
  defp parse_file_type(type) when is_atom(type), do: type

  defp parse_file_type(type) when is_binary(type) do
    case @file_type_mapping[type] do
      nil -> :markdown
      ft -> ft
    end
  end

  defp parse_timestamps(nil) do
    now = DateTime.utc_now()
    %{created_at: now, updated_at: now}
  end

  defp parse_timestamps(ts) when is_map(ts) do
    now = DateTime.utc_now()

    %{
      created_at: parse_datetime(ts["created_at"] || ts[:created_at]) || now,
      updated_at: parse_datetime(ts["updated_at"] || ts[:updated_at]) || now
    }
  end

  defp parse_datetime(nil), do: nil
  defp parse_datetime(%DateTime{} = dt), do: dt

  defp parse_datetime(str) when is_binary(str) do
    case DateTime.from_iso8601(str) do
      {:ok, dt, _} -> dt
      _ -> nil
    end
  end

  defp timestamps_to_json(ts) do
    %{
      "created_at" => format_datetime(ts.created_at),
      "updated_at" => format_datetime(ts.updated_at)
    }
  end

  defp format_datetime(nil), do: nil
  defp format_datetime(%DateTime{} = dt), do: DateTime.to_iso8601(dt)
end
