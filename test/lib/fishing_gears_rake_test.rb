require "test_helper"
require "rake"

class FishingGearsRakeTest < ActiveSupport::TestCase
  include DirectoryTestSupport # with_env

  HEADER = "Local Name,Fishing Gear,Fishing Gear Type,Size ,Unit,Fishing Gear License Fee (BND)".freeze

  setup do
    Rails.application.load_tasks if Rake::Task.tasks.none? { it.name == "fishing_gears:import" }
    @file = Tempfile.new(["fishing_gears", ".csv"])
  end

  teardown { @file.close! }

  def run_import(*rows)
    @file.write([HEADER, *rows].join("\n"))
    @file.flush
    task = Rake::Task["fishing_gears:import"]
    task.reenable
    with_env({ "FILE" => @file.path, "DRY_RUN" => nil }) { capture_io { task.invoke } }
  end

  test "imports the CSV named by FILE" do
    out, = run_import("Jaul,Handline,Line,12,pieces,BND 3.00")

    assert_match(/Created \(1\): Handline/, out)
    assert FishingGear.exists?(name: "Handline")
  end

  test "aborts and saves nothing when the CSV is invalid" do
    assert_raises(SystemExit) { run_import("Jaul,Handline,Line,12,pieces,BND abc") }
    assert_not FishingGear.exists?(name: "Handline")
  end
end
