require "test_helper"

module CaptureReports
  class CreateTest < ActiveSupport::TestCase
    %w[small_scale_company small_scale_full_time small_scale_part_time].each do |category|
      test "#{category} report is verified on creation without a reviewer" do
        report = create_report(category)

        assert_equal ["verified", nil], report.reload.values_at(:capture_report_status, :reviewed_by_id)
        assert_not_nil report.reviewed_at
      end
    end

    test "small-scale verification is recorded in the history without an actor" do
      report = create_report("small_scale_company")
      history = ManifestHistory.find_by!(manifest_id: report.manifest_id, status_type: "capture_report_status")

      assert_equal ["verify!", "verified", nil], history.values_at(:action, :to_state, :changed_by_id)
      assert_equal Create::NO_VERIFICATION_REMARKS, history.remarks
    end

    test "commercial report waits for a DoFi Officer" do
      report = create_report("commercial")

      assert_equal ["pending_verification", nil], report.reload.values_at(:capture_report_status, :reviewed_at)
    end

    private

    def create_report(category)
      manifest = create(:manifest, fisherman_category: category)
      Create.call(manifest, {}, actor: create(:user)).value!
    end
  end
end
