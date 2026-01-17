defmodule Albedo.Utils.IdPropertyTest do
  use ExUnit.Case, async: true
  use PropCheck

  alias Albedo.Utils.Id

  describe "slugify/1 properties" do
    property "result contains only lowercase alphanumeric and hyphens" do
      forall s <- utf8() do
        result = Id.slugify(s)
        String.match?(result, ~r/^[a-z0-9-]*$/)
      end
    end

    property "result has no leading or trailing hyphens" do
      forall s <- non_empty(utf8()) do
        result = Id.slugify(s)

        result == "" or
          (not String.starts_with?(result, "-") and not String.ends_with?(result, "-"))
      end
    end

    property "result has no consecutive hyphens" do
      forall s <- utf8() do
        result = Id.slugify(s)
        not String.contains?(result, "--")
      end
    end

    property "idempotent - slugifying twice equals slugifying once" do
      forall s <- utf8() do
        once = Id.slugify(s)
        twice = Id.slugify(once)
        once == twice
      end
    end

    property "lowercase input produces same result" do
      forall s <- utf8() do
        Id.slugify(s) == Id.slugify(String.downcase(s))
      end
    end

    property "non-binary input returns empty string" do
      forall input <- oneof([integer(), atom(), list(integer()), nil]) do
        Id.slugify(input) == ""
      end
    end
  end

  describe "generate_unique_dir_name/2 properties" do
    property "returns slugified name when no conflicts" do
      forall name <- non_empty_string() do
        result = Id.generate_unique_dir_name(name, [])
        result == Id.slugify(name)
      end
    end

    property "appends suffix when conflict exists" do
      forall name <- non_empty_string() do
        slug = Id.slugify(name)
        result = Id.generate_unique_dir_name(name, [slug])
        result == "#{slug}-1"
      end
    end
  end

  defp non_empty_string do
    such_that(s <- utf8(), when: s != "" and String.trim(s) != "")
  end
end
