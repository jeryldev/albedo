defmodule Albedo.Utils.Id do
  @moduledoc """
  Shared ID utilities for projects and directory naming.
  For UUID generation, use `Ecto.UUID.generate/0`.
  """

  @doc """
  Generates a unique project directory name, checking for duplicates.

  The name is slugified (spaces become hyphens, lowercase).
  If a duplicate exists, appends -1, -2, etc.

  ## Examples

      iex> Albedo.Utils.Id.generate_unique_dir_name("My Project", [])
      "my-project"

      iex> Albedo.Utils.Id.generate_unique_dir_name("My Project", ["my-project"])
      "my-project-1"
  """
  def generate_unique_dir_name(name, existing_names)
      when is_binary(name) and is_list(existing_names) do
    base_name = slugify(name)
    find_unique_name(base_name, existing_names)
  end

  defp find_unique_name(base_name, existing_names) do
    if base_name in existing_names do
      find_unique_name_with_suffix(base_name, existing_names, 1)
    else
      base_name
    end
  end

  defp find_unique_name_with_suffix(base_name, existing_names, n) do
    candidate = "#{base_name}-#{n}"

    if candidate in existing_names do
      find_unique_name_with_suffix(base_name, existing_names, n + 1)
    else
      candidate
    end
  end

  @doc """
  Converts a string to a URL-safe slug.

  Replaces non-alphanumeric characters with hyphens and trims leading/trailing hyphens.

  ## Examples

      iex> Albedo.Utils.Id.slugify("Hello World!")
      "hello-world"

      iex> Albedo.Utils.Id.slugify("Add user authentication")
      "add-user-authentication"
  """
  def slugify(string) when is_binary(string) do
    string
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  def slugify(_), do: ""
end
