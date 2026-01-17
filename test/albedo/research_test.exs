defmodule Albedo.ResearchTest do
  use ExUnit.Case, async: true

  alias Albedo.Research
  alias Albedo.Research.ResearchFile

  @test_dir System.tmp_dir!() <> "/albedo_research_test_#{System.unique_integer([:positive])}"

  setup do
    File.mkdir_p!(@test_dir)

    on_exit(fn ->
      File.rm_rf!(@test_dir)
    end)

    {:ok, project_dir: @test_dir}
  end

  describe "new/1" do
    test "creates empty research data" do
      data = Research.new("test-project")

      assert data.version == "1.0"
      assert data.project_id == "test-project"
      assert data.files == []
      assert data.created_at != nil
      assert data.updated_at != nil
    end
  end

  describe "save/2 and load/1" do
    test "saves and loads research data", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data_with_file, _file} = Research.add(data, %{title: "Test File"})

      assert :ok = Research.save(project_dir, data_with_file)
      assert File.exists?(Path.join(project_dir, "research.json"))

      {:ok, loaded} = Research.load(project_dir)

      assert loaded.project_id == "test-project"
      assert length(loaded.files) == 1
      assert hd(loaded.files).title == "Test File"
    end

    test "load returns empty data for missing file", %{project_dir: project_dir} do
      {:ok, data} = Research.load(project_dir)

      assert data.project_id == Path.basename(project_dir)
      assert data.files == []
    end
  end

  describe "add/2" do
    test "adds a new research file with UUID" do
      data = Research.new("test-project")

      {:ok, updated_data, file} = Research.add(data, %{title: "Domain Research"})

      assert is_binary(file.id)
      assert String.length(file.id) == 36
      assert file.id =~ ~r/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
      assert file.title == "Domain Research"
      assert file.file_type == :markdown
      assert file.filename == "domain_research.md"
      assert length(updated_data.files) == 1
    end

    test "generates unique UUIDs for each file" do
      data = Research.new("test-project")

      {:ok, data, file1} = Research.add(data, %{title: "First"})
      {:ok, data, file2} = Research.add(data, %{title: "Second"})
      {:ok, _data, file3} = Research.add(data, %{title: "Third"})

      assert file1.id != file2.id
      assert file2.id != file3.id
      assert file1.id != file3.id
      assert String.length(file1.id) == 36
      assert String.length(file2.id) == 36
      assert String.length(file3.id) == 36
    end

    test "respects file_type option" do
      data = Research.new("test-project")

      {:ok, _data, file} = Research.add(data, %{title: "API Notes", file_type: :json})

      assert file.file_type == :json
      assert file.filename == "api_notes.json"
    end
  end

  describe "get/2" do
    test "returns file by ID" do
      data = Research.new("test-project")
      {:ok, data, file1} = Research.add(data, %{title: "First"})
      {:ok, data, file2} = Research.add(data, %{title: "Second"})

      found1 = Research.get(data, file1.id)
      assert found1.title == "First"

      found2 = Research.get(data, file2.id)
      assert found2.title == "Second"
    end

    test "returns nil for non-existent ID" do
      data = Research.new("test-project")
      assert Research.get(data, "00000000-0000-0000-0000-000000000000") == nil
    end
  end

  describe "get_by_filename/2" do
    test "returns file by filename" do
      data = Research.new("test-project")
      {:ok, data, _} = Research.add(data, %{title: "Domain Research"})

      file = Research.get_by_filename(data, "domain_research.md")
      assert file.title == "Domain Research"
    end

    test "returns nil for non-existent filename" do
      data = Research.new("test-project")
      assert Research.get_by_filename(data, "nonexistent.md") == nil
    end
  end

  describe "edit/3" do
    test "edits file title" do
      data = Research.new("test-project")
      {:ok, data, original_file} = Research.add(data, %{title: "Original"})

      {:ok, updated_data, file} = Research.edit(data, original_file.id, %{title: "Updated"})

      assert file.title == "Updated"
      assert hd(updated_data.files).title == "Updated"
    end

    test "returns error for non-existent ID" do
      data = Research.new("test-project")

      assert {:error, :not_found} =
               Research.edit(data, "00000000-0000-0000-0000-000000000000", %{title: "New"})
    end
  end

  describe "delete/2" do
    test "deletes file by ID" do
      data = Research.new("test-project")
      {:ok, data, file1} = Research.add(data, %{title: "First"})
      {:ok, data, _file2} = Research.add(data, %{title: "Second"})

      {:ok, updated_data, deleted} = Research.delete(data, file1.id)

      assert deleted.title == "First"
      assert length(updated_data.files) == 1
      assert hd(updated_data.files).title == "Second"
    end

    test "returns error for non-existent ID" do
      data = Research.new("test-project")

      assert {:error, :not_found} =
               Research.delete(data, "00000000-0000-0000-0000-000000000000")
    end
  end

  describe "list/2" do
    test "returns all files by default" do
      data = Research.new("test-project")
      {:ok, data, _} = Research.add(data, %{title: "First"})
      {:ok, data, _} = Research.add(data, %{title: "Second"})

      files = Research.list(data)
      assert length(files) == 2
    end

    test "filters by type" do
      data = Research.new("test-project")
      {:ok, data, _} = Research.add(data, %{title: "Markdown File", file_type: :markdown})
      {:ok, data, _} = Research.add(data, %{title: "JSON File", file_type: :json})

      markdown_files = Research.list(data, type: :markdown)
      assert length(markdown_files) == 1
      assert hd(markdown_files).file_type == :markdown

      json_files = Research.list(data, type: :json)
      assert length(json_files) == 1
      assert hd(json_files).file_type == :json
    end
  end

  describe "create_file/3" do
    test "creates file on disk", %{project_dir: project_dir} do
      data = Research.new("test-project")

      {:ok, _updated_data, file} =
        Research.create_file(project_dir, data, %{title: "New File"})

      file_path = Path.join(project_dir, file.filename)
      assert File.exists?(file_path)

      content = File.read!(file_path)
      assert content == "# New File\n\n"
    end

    test "creates JSON file with empty object", %{project_dir: project_dir} do
      data = Research.new("test-project")

      {:ok, _updated_data, file} =
        Research.create_file(project_dir, data, %{title: "Data", file_type: :json})

      file_path = Path.join(project_dir, file.filename)
      content = File.read!(file_path)
      assert content == "{}\n"
    end

    test "creates file with description", %{project_dir: project_dir} do
      data = Research.new("test-project")

      {:ok, _updated_data, file} =
        Research.create_file(project_dir, data, %{
          title: "Custom",
          description: "Custom content here"
        })

      file_path = Path.join(project_dir, file.filename)
      content = File.read!(file_path)
      assert content == "# Custom\n\nCustom content here"
    end
  end

  describe "update_file/4" do
    test "updates file description on disk", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data, file} = Research.create_file(project_dir, data, %{title: "Test"})

      {:ok, _updated_data, _} =
        Research.update_file(project_dir, data, file.id, %{description: "Updated content"})

      file_path = Path.join(project_dir, file.filename)
      content = File.read!(file_path)
      assert content == "# Test\n\nUpdated content"
    end

    test "updates title without affecting disk", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data, file} = Research.create_file(project_dir, data, %{title: "Original"})

      {:ok, updated_data, updated_file} =
        Research.update_file(project_dir, data, file.id, %{title: "New Title"})

      assert updated_file.title == "New Title"
      assert hd(updated_data.files).title == "New Title"

      file_path = Path.join(project_dir, file.filename)
      assert File.exists?(file_path)
    end
  end

  describe "delete_file/3" do
    test "deletes file from disk", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data, file} = Research.create_file(project_dir, data, %{title: "To Delete"})

      file_path = Path.join(project_dir, file.filename)
      assert File.exists?(file_path)

      {:ok, updated_data, _deleted} = Research.delete_file(project_dir, data, file.id)

      refute File.exists?(file_path)
      assert updated_data.files == []
    end

    test "succeeds even if file already deleted from disk", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data, file} = Research.add(data, %{title: "Ghost File"})

      {:ok, updated_data, _deleted} = Research.delete_file(project_dir, data, file.id)

      assert updated_data.files == []
    end
  end

  describe "read_file_content/2" do
    test "reads file content from disk", %{project_dir: project_dir} do
      data = Research.new("test-project")

      {:ok, _data, file} =
        Research.create_file(project_dir, data, %{title: "Readable", description: "Hello World"})

      {:ok, content} = Research.read_file_content(project_dir, file)
      assert content == "# Readable\n\nHello World"
    end

    test "returns error for missing file", %{project_dir: project_dir} do
      file = %ResearchFile{
        id: "1",
        title: "Missing",
        filename: "missing.md",
        file_type: :markdown,
        timestamps: %{created_at: DateTime.utc_now(), updated_at: DateTime.utc_now()}
      }

      assert {:error, {:file_read, :enoent}} = Research.read_file_content(project_dir, file)
    end
  end

  describe "sync_with_disk/2" do
    test "discovers new files on disk", %{project_dir: project_dir} do
      File.write!(Path.join(project_dir, "discovered.md"), "# Discovered")
      File.write!(Path.join(project_dir, "another.md"), "# Another")

      data = Research.new("test-project")
      synced = Research.sync_with_disk(project_dir, data)

      assert length(synced.files) == 2

      filenames = Enum.map(synced.files, & &1.filename)
      assert "another.md" in filenames
      assert "discovered.md" in filenames
    end

    test "preserves existing tracked files", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data, file} = Research.create_file(project_dir, data, %{title: "Existing"})

      File.write!(Path.join(project_dir, "new.md"), "# New")

      synced = Research.sync_with_disk(project_dir, data)

      assert length(synced.files) == 2
      existing = Enum.find(synced.files, &(&1.id == file.id))
      assert existing.title == "Existing"
    end

    test "removes entries for deleted files", %{project_dir: project_dir} do
      data = Research.new("test-project")
      {:ok, data, file} = Research.create_file(project_dir, data, %{title: "Will Delete"})

      File.rm!(Path.join(project_dir, file.filename))

      synced = Research.sync_with_disk(project_dir, data)

      assert synced.files == []
    end

    test "parses title and description from markdown files", %{project_dir: project_dir} do
      content = """
      # Domain Research

      This is the description content.
      It can span multiple lines.

      ## Section Header

      More content here.
      """

      File.write!(Path.join(project_dir, "domain_research.md"), content)

      data = Research.new("test-project")
      synced = Research.sync_with_disk(project_dir, data)

      assert length(synced.files) == 1
      file = hd(synced.files)
      assert file.title == "Domain Research"
      assert file.description =~ "This is the description content."
      assert file.description =~ "It can span multiple lines."
    end

    test "extracts title from markdown header", %{project_dir: project_dir} do
      File.write!(
        Path.join(project_dir, "tech_stack.md"),
        "# Tech Stack Analysis\n\nSome content"
      )

      data = Research.new("test-project")
      synced = Research.sync_with_disk(project_dir, data)

      file = hd(synced.files)
      assert file.title == "Tech Stack Analysis"
      assert file.description == "Some content"
    end

    test "handles files without markdown header", %{project_dir: project_dir} do
      File.write!(Path.join(project_dir, "no_header.md"), "Just some content without header")

      data = Research.new("test-project")
      synced = Research.sync_with_disk(project_dir, data)

      file = hd(synced.files)
      assert file.title == "No header"
    end

    test "handles empty files", %{project_dir: project_dir} do
      File.write!(Path.join(project_dir, "empty.md"), "")

      data = Research.new("test-project")
      synced = Research.sync_with_disk(project_dir, data)

      file = hd(synced.files)
      assert file.title == "Empty"
      assert file.description == nil
    end
  end
end
