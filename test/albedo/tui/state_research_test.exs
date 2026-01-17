defmodule Albedo.TUI.StateResearchTest do
  use ExUnit.Case, async: true

  alias Albedo.TUI.State

  @test_dir System.tmp_dir!() <>
              "/albedo_tui_state_research_#{System.unique_integer([:positive])}"

  setup do
    File.mkdir_p!(@test_dir)

    on_exit(fn ->
      File.rm_rf!(@test_dir)
    end)

    {:ok, project_dir: @test_dir}
  end

  describe "research panel navigation" do
    test "move_up decrements selected_file in research panel" do
      files = [build_research_file("a.md"), build_research_file("b.md")]

      state = %State{
        State.new()
        | selected_file: 1,
          active_panel: :research,
          research_files: files
      }

      result = State.move_up(state)

      assert result.selected_file == 0
    end

    test "move_up does not go below 0 for research files" do
      files = [build_research_file("a.md")]

      state = %State{
        State.new()
        | selected_file: 0,
          active_panel: :research,
          research_files: files
      }

      result = State.move_up(state)

      assert result.selected_file == 0
    end

    test "move_down increments selected_file in research panel" do
      files = [build_research_file("a.md"), build_research_file("b.md")]

      state = %State{
        State.new()
        | selected_file: 0,
          active_panel: :research,
          research_files: files
      }

      result = State.move_down(state)

      assert result.selected_file == 1
    end

    test "move_down does not exceed research file count" do
      files = [build_research_file("a.md"), build_research_file("b.md")]

      state = %State{
        State.new()
        | selected_file: 1,
          active_panel: :research,
          research_files: files
      }

      result = State.move_down(state)

      assert result.selected_file == 1
    end
  end

  describe "current_research_file/1" do
    test "returns current file when selected" do
      files = [build_research_file("a.md"), build_research_file("b.md")]
      state = %State{State.new() | selected_file: 1, research_files: files}

      result = State.current_research_file(state)

      assert result.filename == "b.md"
    end

    test "returns nil when no file selected" do
      state = %State{State.new() | selected_file: nil, research_files: []}

      result = State.current_research_file(state)

      assert result == nil
    end

    test "returns nil when files list is empty" do
      state = %State{State.new() | selected_file: 0, research_files: []}

      result = State.current_research_file(state)

      assert result == nil
    end
  end

  describe "view_current_file/1" do
    test "sets viewed_file and switches to research detail" do
      files = [build_research_file("a.md"), build_research_file("b.md")]
      state = %State{State.new() | selected_file: 1, research_files: files}

      result = State.view_current_file(state)

      assert result.viewed_file == 1
      assert result.detail_content == :research
      assert result.detail_scroll == 0
    end

    test "does nothing when no file selected" do
      state = %State{State.new() | selected_file: nil, research_files: []}

      result = State.view_current_file(state)

      assert result == state
    end
  end

  describe "reload_research_files/2" do
    test "reloads files from disk", %{project_dir: project_dir} do
      File.write!(Path.join(project_dir, "test1.md"), "# Test 1")
      File.write!(Path.join(project_dir, "test2.md"), "# Test 2")

      state = State.new()
      result = State.reload_research_files(state, project_dir)

      assert length(result.research_files) == 2
      filenames = Enum.map(result.research_files, & &1.filename)
      assert "test1.md" in filenames
      assert "test2.md" in filenames
    end

    test "clears files when directory is empty", %{project_dir: project_dir} do
      files = [build_research_file("old.md")]
      state = %State{State.new() | research_files: files}

      result = State.reload_research_files(state, project_dir)

      assert result.research_files == []
    end

    test "preserves selection by file ID after reload", %{project_dir: project_dir} do
      {:ok, research_data} = Albedo.Research.load(project_dir)

      {:ok, research_data, file1} =
        Albedo.Research.create_file(project_dir, research_data, %{title: "First"})

      {:ok, research_data, file2} =
        Albedo.Research.create_file(project_dir, research_data, %{title: "Second"})

      :ok = Albedo.Research.save(project_dir, research_data)

      files = [file1, file2]

      state = %State{
        State.new()
        | research_files: files,
          selected_file: 1,
          viewed_file: 1
      }

      result = State.reload_research_files(state, project_dir)

      selected_file = State.current_research_file(result)
      assert selected_file.id == file2.id
    end
  end

  describe "load_project_without_tickets/2" do
    test "loads research files for project", %{project_dir: project_dir} do
      File.write!(Path.join(project_dir, "research.md"), "# Research")
      File.write!(Path.join(project_dir, "notes.md"), "# Notes")

      state = State.new()
      result = State.load_project_without_tickets(state, project_dir)

      assert result.project_dir == project_dir
      assert length(result.research_files) == 2
      assert result.selected_file == nil
    end

    test "sets selected_file to nil when no files", %{project_dir: project_dir} do
      state = State.new()
      result = State.load_project_without_tickets(state, project_dir)

      assert result.project_dir == project_dir
      assert result.research_files == []
      assert result.selected_file == nil
    end
  end

  describe "set_active_panel/2 with research" do
    test "sets active panel to research" do
      state = State.new()
      result = State.set_active_panel(state, :research)

      assert result.active_panel == :research
    end

    test "preserves selected_file when switching to research" do
      files = [build_research_file("a.md")]

      state = %State{
        State.new()
        | selected_file: 0,
          research_files: files,
          active_panel: :tickets
      }

      result = State.set_active_panel(state, :research)

      assert result.active_panel == :research
      assert result.selected_file == 0
    end
  end

  defp build_research_file(filename) do
    %Albedo.Research.ResearchFile{
      id: System.unique_integer([:positive]) |> to_string(),
      title: Path.rootname(filename),
      description: nil,
      filename: filename,
      file_type: :markdown,
      timestamps: %{created_at: DateTime.utc_now(), updated_at: DateTime.utc_now()}
    }
  end
end
