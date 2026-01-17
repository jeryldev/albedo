defmodule Albedo.Utils.IdTest do
  use ExUnit.Case, async: true

  alias Albedo.Utils.Id

  describe "generate_unique_dir_name/2" do
    test "slugifies the name" do
      assert Id.generate_unique_dir_name("My Project", []) == "my-project"
    end

    test "replaces spaces with hyphens" do
      assert Id.generate_unique_dir_name("Hello World Test", []) == "hello-world-test"
    end

    test "returns base name when no duplicates exist" do
      existing = ["other-project", "another-one"]
      assert Id.generate_unique_dir_name("My Project", existing) == "my-project"
    end

    test "appends -1 when duplicate exists" do
      existing = ["my-project"]
      assert Id.generate_unique_dir_name("My Project", existing) == "my-project-1"
    end

    test "appends -2 when -1 also exists" do
      existing = ["my-project", "my-project-1"]
      assert Id.generate_unique_dir_name("My Project", existing) == "my-project-2"
    end

    test "finds next available number in sequence" do
      existing = ["my-project", "my-project-1", "my-project-2", "my-project-3"]
      assert Id.generate_unique_dir_name("My Project", existing) == "my-project-4"
    end

    test "handles gaps in sequence" do
      existing = ["my-project", "my-project-2", "my-project-5"]
      assert Id.generate_unique_dir_name("My Project", existing) == "my-project-1"
    end

    test "handles special characters in name" do
      assert Id.generate_unique_dir_name("Test! Project @#$", []) == "test-project"
    end

    test "handles empty existing list" do
      assert Id.generate_unique_dir_name("New Project", []) == "new-project"
    end
  end

  describe "slugify/1" do
    test "converts to lowercase" do
      assert Id.slugify("Hello World") == "hello-world"
    end

    test "replaces non-alphanumeric with hyphens" do
      assert Id.slugify("Hello! World?") == "hello-world"
    end

    test "trims leading and trailing hyphens" do
      assert Id.slugify("!Hello World!") == "hello-world"
    end

    test "replaces multiple special chars with single hyphen" do
      assert Id.slugify("Hello   World") == "hello-world"
      assert Id.slugify("Hello---World") == "hello-world"
    end

    test "handles already lowercase string" do
      assert Id.slugify("hello-world") == "hello-world"
    end

    test "returns empty string for non-binary input" do
      assert Id.slugify(nil) == ""
      assert Id.slugify(123) == ""
    end

    test "handles empty string" do
      assert Id.slugify("") == ""
    end

    test "preserves numbers" do
      assert Id.slugify("Test 123 Task") == "test-123-task"
    end
  end
end
