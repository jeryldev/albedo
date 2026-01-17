defmodule Albedo.CLI.Commands.ResearchTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Albedo.CLI
  alias Albedo.Research

  @project_id "test-research-project"

  setup_all do
    Application.put_env(:albedo, :test_mode, true)
    config = Albedo.Config.load!()
    projects_dir = Albedo.Config.projects_dir(config)
    project_dir = Path.join(projects_dir, @project_id)

    File.mkdir_p!(project_dir)

    project_json = %{
      "id" => @project_id,
      "codebase_path" => ".",
      "task" => "Test research CLI",
      "state" => "completed",
      "created_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "updated_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "config" => %{},
      "phases" => %{},
      "clarifying_questions" => [],
      "summary" => nil,
      "research_files" => []
    }

    File.write!(Path.join(project_dir, "project.json"), Jason.encode!(project_json, pretty: true))

    on_exit(fn ->
      File.rm_rf!(project_dir)
      Application.put_env(:albedo, :test_mode, false)
    end)

    {:ok, project_dir: project_dir}
  end

  defp run_cli_safely(args) do
    capture_io(fn ->
      try do
        CLI.main(args)
      catch
        :throw, {:cli_halt, _} -> :ok
        :exit, _ -> :ok
      end
    end)
  end

  describe "research help" do
    test "displays help with help subcommand" do
      output = run_cli_safely(["research", "help"])
      assert output =~ "albedo research"
      assert output =~ "USAGE:"
      assert output =~ "SUBCOMMANDS:"
      assert output =~ "list"
      assert output =~ "show"
      assert output =~ "create"
      assert output =~ "edit"
      assert output =~ "delete"
      assert output =~ "sync"
    end
  end

  describe "research list" do
    test "lists research files for project" do
      output = run_cli_safely(["research", "list", "--project", @project_id])
      assert output =~ "Project: #{@project_id}"
    end

    test "shows empty message when no files" do
      output = run_cli_safely(["research", "--project", @project_id])
      assert output =~ "No research files found" or output =~ "Total:"
    end
  end

  describe "research create" do
    test "creates a new research file", %{project_dir: project_dir} do
      output =
        run_cli_safely(["research", "create", "Test Research File", "--project", @project_id])

      assert output =~ "Created research file"
      assert output =~ "test_research_file.md"

      file_path = Path.join(project_dir, "test_research_file.md")
      assert File.exists?(file_path)

      File.rm!(file_path)
      {:ok, data} = Research.load(project_dir)
      Research.save(project_dir, %{data | files: []})
    end

    test "creates JSON file with --type option", %{project_dir: project_dir} do
      output =
        run_cli_safely([
          "research",
          "create",
          "API Notes",
          "--project",
          @project_id,
          "--type",
          "json"
        ])

      assert output =~ "Created research file"
      assert output =~ "api_notes.json"

      file_path = Path.join(project_dir, "api_notes.json")
      assert File.exists?(file_path)

      File.rm!(file_path)
      {:ok, data} = Research.load(project_dir)
      Research.save(project_dir, %{data | files: []})
    end

    test "requires title" do
      output = run_cli_safely(["research", "create", "--project", @project_id])
      assert output =~ "Title is required"
    end
  end

  describe "research show" do
    test "shows file content", %{project_dir: project_dir} do
      {:ok, data} = Research.load(project_dir)
      {:ok, updated_data, file} = Research.create_file(project_dir, data, %{title: "Show Test"})
      :ok = Research.save(project_dir, updated_data)

      output = run_cli_safely(["research", "show", file.id, "--project", @project_id])
      assert output =~ "Research File"
      assert output =~ "Show Test"
      assert output =~ "Filename:"

      File.rm!(Path.join(project_dir, file.filename))
      Research.save(project_dir, %{updated_data | files: []})
    end

    test "shows JSON output with --json flag", %{project_dir: project_dir} do
      {:ok, data} = Research.load(project_dir)
      {:ok, updated_data, file} = Research.create_file(project_dir, data, %{title: "JSON Test"})
      :ok = Research.save(project_dir, updated_data)

      output = run_cli_safely(["research", "show", file.id, "--project", @project_id, "--json"])
      assert output =~ "\"title\":"
      assert output =~ "JSON Test"

      File.rm!(Path.join(project_dir, file.filename))
      Research.save(project_dir, %{updated_data | files: []})
    end

    test "handles non-existent file" do
      output = run_cli_safely(["research", "show", "999", "--project", @project_id])
      assert output =~ "not found"
    end
  end

  describe "research delete" do
    test "deletes file with --yes flag", %{project_dir: project_dir} do
      {:ok, data} = Research.load(project_dir)

      {:ok, updated_data, file} =
        Research.create_file(project_dir, data, %{title: "Delete Test"})

      :ok = Research.save(project_dir, updated_data)

      file_path = Path.join(project_dir, file.filename)
      assert File.exists?(file_path)

      output =
        run_cli_safely(["research", "delete", file.id, "--project", @project_id, "--yes"])

      assert output =~ "Deleted"
      refute File.exists?(file_path)

      Research.save(project_dir, %{updated_data | files: []})
    end

    test "handles non-existent file" do
      output = run_cli_safely(["research", "delete", "999", "--project", @project_id, "--yes"])
      assert output =~ "No matching files found"
    end

    test "requires file ID" do
      output = run_cli_safely(["research", "delete", "--project", @project_id])
      assert output =~ "No file ID specified"
    end
  end

  describe "research sync" do
    test "syncs with files on disk", %{project_dir: project_dir} do
      File.write!(Path.join(project_dir, "discovered_sync.md"), "# Sync Test")

      output = run_cli_safely(["research", "sync", "--project", @project_id])
      assert output =~ "Synced" or output =~ "sync" or output =~ "file"

      File.rm!(Path.join(project_dir, "discovered_sync.md"))
      {:ok, data} = Research.load(project_dir)
      Research.save(project_dir, %{data | files: []})
    end
  end

  describe "unknown subcommand" do
    test "reports unknown subcommand" do
      output = run_cli_safely(["research", "unknown", "--project", @project_id])
      assert output =~ "Unknown research subcommand"
    end
  end
end
