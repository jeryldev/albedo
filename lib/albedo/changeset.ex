defmodule Albedo.Changeset do
  @moduledoc """
  Schemaless changeset wrapper for data validation and casting.
  Uses Ecto.Changeset internally with additional enum and list casting support.

  ## Usage

      defmodule MySchema do
        @types %{
          name: :string,
          age: :integer,
          status: {:enum, [:active, :inactive], %{"active" => :active}}
        }

        def changeset(data \\\\ %{}, attrs) do
          {data, @types}
          |> Changeset.cast(attrs, [:name, :age, :status])
          |> Changeset.validate_required([:name])
        end
      end

  ## Supported Types

  - Standard Ecto types: `:string`, `:integer`, `:boolean`, `:map`, `:utc_datetime`
  - `{:enum, values}` - Enum with allowed atom values
  - `{:enum, values, mapping}` - Enum with string-to-atom mapping
  - `:list` - Lists (comma-separated strings parsed)
  """

  @doc """
  Creates a new changeset from data and types, casting the given params.
  """
  def cast({data, types}, params, permitted) when is_map(data) and is_map(types) do
    params = normalize_params(params)
    {ecto_types, enum_specs} = extract_ecto_types(types, permitted)
    enum_fields = Map.keys(enum_specs)
    non_enum_permitted = Enum.reject(permitted, &(&1 in enum_fields))

    params = preprocess_strings(params, types, permitted)
    params = preprocess_lists(params, types, permitted)

    {data, ecto_types}
    |> Ecto.Changeset.cast(params, non_enum_permitted)
    |> apply_enum_changes(params, enum_specs)
    |> validate_enums(params, enum_specs)
  end

  @doc """
  Validates that required fields are present in the changeset.
  """
  def validate_required(%Ecto.Changeset{} = changeset, fields) when is_list(fields) do
    Ecto.Changeset.validate_required(changeset, fields)
  end

  @doc """
  Adds an error to the changeset.
  """
  def add_error(%Ecto.Changeset{} = changeset, field, message, keys \\ []) do
    Ecto.Changeset.add_error(changeset, field, message, keys)
  end

  @doc """
  Gets a field value, checking changes first, then data.
  """
  def get_field(%Ecto.Changeset{} = changeset, field, default \\ nil) do
    Ecto.Changeset.get_field(changeset, field, default)
  end

  @doc """
  Gets a change value, or default if not changed.
  """
  def get_change(%Ecto.Changeset{} = changeset, field, default \\ nil) do
    Ecto.Changeset.get_change(changeset, field, default)
  end

  @doc """
  Puts a change into the changeset.
  """
  def put_change(%Ecto.Changeset{} = changeset, field, value) do
    Ecto.Changeset.put_change(changeset, field, value)
  end

  @doc """
  Applies changes to data, returning the updated data map.
  Does not check validity.
  """
  def apply_changes(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.apply_changes(changeset)
  end

  @doc """
  Applies the changeset with an action, returning {:ok, data} or {:error, changeset}.
  """
  def apply_action(%Ecto.Changeset{} = changeset, action) do
    Ecto.Changeset.apply_action(changeset, action)
  end

  defp normalize_params(params) when is_map(params), do: params
  defp normalize_params(_), do: %{}

  defp preprocess_strings(params, types, permitted) do
    Enum.reduce(permitted, params, fn field, acc ->
      case Map.get(types, field) do
        :string ->
          {key, value} = get_param(acc, field)
          processed = process_string(value)

          cond do
            is_nil(key) -> acc
            is_nil(processed) -> Map.delete(acc, key)
            true -> Map.put(acc, key, processed)
          end

        _ ->
          acc
      end
    end)
  end

  defp get_param(params, field) do
    case Map.fetch(params, field) do
      {:ok, value} -> {field, value}
      :error ->
        string_key = to_string(field)
        case Map.fetch(params, string_key) do
          {:ok, value} -> {string_key, value}
          :error -> {nil, nil}
        end
    end
  end

  defp get_param_value(params, field) do
    Map.get(params, field) || Map.get(params, to_string(field))
  end

  defp process_string(nil), do: nil
  defp process_string(value) when is_binary(value) do
    trimmed = String.trim(value)
    if trimmed == "", do: nil, else: trimmed
  end
  defp process_string(value), do: value

  defp extract_ecto_types(types, permitted) do
    Enum.reduce(permitted, {%{}, %{}}, fn field, {ecto_acc, enum_acc} ->
      case Map.get(types, field) do
        {:enum, values} ->
          {Map.put(ecto_acc, field, :any), Map.put(enum_acc, field, {values, nil})}

        {:enum, values, mapping} ->
          {Map.put(ecto_acc, field, :any), Map.put(enum_acc, field, {values, mapping})}

        :list ->
          {Map.put(ecto_acc, field, {:array, :string}), enum_acc}

        :datetime ->
          {Map.put(ecto_acc, field, :utc_datetime), enum_acc}

        type ->
          {Map.put(ecto_acc, field, type), enum_acc}
      end
    end)
  end

  defp apply_enum_changes(changeset, params, enum_specs) do
    Enum.reduce(enum_specs, changeset, fn {field, {values, mapping}}, cs ->
      value = get_param_value(params, field)
      converted = convert_enum_value(value, values, mapping)

      if converted do
        Ecto.Changeset.put_change(cs, field, converted)
      else
        cs
      end
    end)
  end

  defp convert_enum_value(nil, _values, _mapping), do: nil
  defp convert_enum_value("", _values, _mapping), do: nil
  defp convert_enum_value(value, _values, _mapping) when is_atom(value), do: value

  defp convert_enum_value(value, values, nil) when is_binary(value) do
    downcased = String.downcase(value)
    Enum.find(values, fn atom -> Atom.to_string(atom) == downcased end)
  end

  defp convert_enum_value(value, _values, mapping) when is_binary(value) do
    Map.get(mapping, String.downcase(value))
  end

  defp preprocess_lists(params, types, permitted) do
    Enum.reduce(permitted, params, fn field, acc ->
      if Map.get(types, field) == :list do
        {key, value} = get_param(acc, field)
        converted = convert_list_value(value)

        cond do
          is_nil(key) -> acc
          is_nil(converted) -> Map.delete(acc, key)
          true -> Map.put(acc, key, converted)
        end
      else
        acc
      end
    end)
  end

  defp convert_list_value(nil), do: nil
  defp convert_list_value(value) when is_list(value), do: value

  defp convert_list_value(value) when is_binary(value) do
    String.split(value, ~r/[,\s]+/, trim: true)
  end

  defp validate_enums(changeset, params, enum_specs) do
    Enum.reduce(enum_specs, changeset, fn {field, {values, _mapping}}, cs ->
      original_value = get_param_value(params, field)
      change_value = Ecto.Changeset.get_change(cs, field)

      cond do
        is_nil(original_value) or original_value == "" ->
          cs

        is_nil(change_value) ->
          Ecto.Changeset.add_error(cs, field, "#{field} is invalid")

        is_atom(change_value) and change_value in values ->
          cs

        true ->
          Ecto.Changeset.add_error(cs, field, "#{field} is invalid")
      end
    end)
  end
end
