require "test_helper"

module FishingGears
  class ImportFromCsvTest < ActiveSupport::TestCase
    HEADER = "Local Name,Fishing Gear,Fishing Gear Type,Size ,Unit,Fishing Gear License Fee (BND)".freeze

    teardown { @files&.each(&:close!) }

    def csv(*rows, header: HEADER)
      file = Tempfile.new(["fishing_gears", ".csv"])
      file.write([header, *rows].join("\n"))
      file.flush
      (@files ||= []) << file
      file.path
    end

    def import(*rows, **)
      ImportFromCsv.call(path: csv(*rows), **)
    end

    test "creates new gears and parses the BND fee and the padded Size header" do
      result = import("Rantau,Drift Gill Net,Net ,732,meters,BND 16.00", "Bubu,Fish Trap,Trap ,1.5,meters,BND 8.00")

      assert_predicate result, :success?
      assert_equal ["Drift Gill Net", "Fish Trap"], result.value![:created]
      trap = FishingGear.find_by!(name: "Fish Trap")

      assert_equal ["Bubu", "Trap", BigDecimal("1.5"), "meters", BigDecimal("8")],
                   [trap.local_name, trap.gear_type, trap.size, trap.unit, trap.fee]
    end

    test "updates the existing gear when the CSV name differs only in case, keeping the CSV's spelling" do
      gear = create(:fishing_gear, name: "Drift Gill Net", local_name: "Jaring", fee: 5)

      result = nil
      assert_no_difference("FishingGear.count") do
        result = import("Rantau,DRIFT GILL NET,Net,732,meters,BND 16.00")
      end

      assert_equal 1, result.value![:updated].size
      assert_equal ["DRIFT GILL NET", "Rantau", BigDecimal("16")], gear.reload.values_at(:name, :local_name, :fee)
    end

    test "a second run with the same CSV changes nothing" do
      row = "Jaul,Handline,Line,12,pieces,BND 3.00"
      import(row)

      result = import(row)

      assert_equal({ created: [], updated: [], unchanged: ["Handline"], not_in_csv: [] }, result.value!)
    end

    test "a name that differs by more than case is a new gear" do
      create(:fishing_gear, name: "Drift Gill Net")

      result = import("Rantau,Drift Gill-Net,Net,732,meters,BND 16.00")

      assert_equal ["Drift Gill-Net"], result.value![:created]
    end

    test "refuses the same gear twice in the CSV" do
      result = import("A,Longline,Line,1,pieces,BND 1", "B,LONGLINE,Line,1,pieces,BND 1")

      assert_match(/lines 2, 3: "Longline", "LONGLINE" are the same gear/, result.failure.first)
      assert_equal 0, FishingGear.count
    end

    test "refuses to guess when the database already has two gears with the same name ignoring case" do
      create(:fishing_gear, name: "Longline")
      create(:fishing_gear, name: "LongLine")

      result = import("Rawai,Longline,Line,52,pieces,BND 13.00")

      assert_match(/the database has 2 gears named "Longline", "LongLine"/, result.failure.first)
    end

    test "refuses a number it cannot read" do
      result = import("Jaul,Handline,Line,12,pieces,BND 3.00", "Bubu,Fish Trap,Trap,x,meters,BND abc")

      assert_equal ['line 3: size "x" is not a number', 'line 3: fee "BND abc" is not a number'], result.failure
      assert_equal 0, FishingGear.count
    end

    test "rolls back the rows already saved when a later row fails model validation" do
      result = nil
      assert_no_difference("FishingGear.count") do
        result = import("Jaul,Handline,Line,12,pieces,BND 3.00", ",Purse Seine,Net,1,pieces,BND 1")
      end

      assert_equal ["line 3 (Purse Seine): Local name can't be blank"], result.failure
    end

    test "refuses a CSV with a missing column" do
      result = ImportFromCsv.call(path: csv("Rantau,Drift Gill Net", header: "Local Name,Fishing Gear"))

      assert_match(/Missing column\(s\): Fishing Gear Type/, result.failure.first)
    end

    test "dry run reports the changes but saves nothing" do
      gear = create(:fishing_gear, name: "Longline", fee: 10)

      result = import("Rawai,Longline,Line,52,pieces,BND 13.00", "Jaul,Handline,Line,12,pieces,BND 3.00",
                      dry_run: true)

      assert_equal [["Handline"], [BigDecimal("10"), BigDecimal("13")]],
                   [result.value![:created], result.value![:updated].first[:changes]["fee"]]
      assert_equal BigDecimal("10"), gear.reload.fee
      assert_not FishingGear.exists?(name: "Handline")
    end

    test "reports gears missing from the CSV and keeps them" do
      trawler = create(:fishing_gear, name: "Trawler")

      result = import("Jaul,Handline,Line,12,pieces,BND 3.00")

      assert_equal ["Trawler"], result.value![:not_in_csv]
      assert FishingGear.exists?(trawler.id)
    end

    test "the committed master-data CSV imports cleanly" do
      result = ImportFromCsv.call(path: Rails.root.join("db/data/fishing_gears.csv"), dry_run: true)

      assert_predicate result, :success?, -> { result.failure.join("\n") }
    end
  end
end
