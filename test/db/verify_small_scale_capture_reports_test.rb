require "test_helper"
require Rails.root.join("db/migrate/20261216110000_verify_small_scale_capture_reports")

class VerifySmallScaleCaptureReportsTest < ActiveSupport::TestCase
  test "completes a manifest waiting for verification and records its gear usage once" do
    manifest, report = legacy_manifest("small_scale_full_time", submitted: true)
    gear = create(:companies_fishing_gear, :approved, company_profile: manifest.company_profile,
                                                      companies_vessel: manifest.companies_vessel, usage_value: 3)
    create(:fishing_gear_detail, capture_report: report, companies_fishing_gear: gear, quantity: 4)

    2.times { run_migration }

    assert_equal %w[verified completed], [report.reload.capture_report_status, manifest.reload.manifest_status]
    assert_equal BigDecimal("7"), gear.reload.usage_value
    assert_equal %w[capture_report_status manifest_status], rerouted_statuses(manifest)
  end

  test "dates the verification by the report's creation, not by the deploy" do
    _, report = legacy_manifest("small_scale_company", submitted: false)
    report.update!(created_at: 10.days.ago)

    run_migration

    assert_equal report.reload.created_at, report.reviewed_at
  end

  test "settles an amendment request and leaves an at-sea manifest at sea" do
    manifest, report = legacy_manifest("small_scale_part_time", submitted: false)
    CaptureReports::RequestAmendment.call(report, actor: create(:user), remarks: "Recheck the weight").value!

    run_migration

    assert_equal ["verified", nil, nil],
                 report.reload.values_at(:capture_report_status, :capture_report_remarks, :reviewed_by_id)
    assert_equal ["at_sea", nil], manifest.reload.values_at(:manifest_status, :capture_report_amendment_remarks)
    assert manifest.manifest_histories.exists?(remarks: "Recheck the weight")
  end

  test "leaves commercial reports and manifests alone" do
    manifest, report = legacy_manifest("commercial", submitted: true)

    run_migration

    assert_equal %w[pending_verification capture_report_submitted],
                 [report.reload.capture_report_status, manifest.reload.manifest_status]
    assert_empty rerouted_statuses(manifest)
  end

  private

  # The factory leaves a report pending, like every report created before small-scale ones stopped needing a review.
  def legacy_manifest(category, submitted:)
    manifest = create(:manifest, fisherman_category: category)
    Manifests::SubmitPortOut.call(manifest, actor: nil).value!
    Manifests::ApprovePortOut.call(manifest, actor: nil).value! if manifest.may_approve_port_out?
    report = create(:capture_report, manifest: manifest)
    Manifests::SubmitPortIn.call(manifest, actor: nil).value! if submitted
    [manifest, report]
  end

  def rerouted_statuses(manifest)
    manifest.manifest_histories.where(action: "system_reroute").order(:status_type).pluck(:status_type)
  end

  def run_migration
    migration = VerifySmallScaleCaptureReports.new
    migration.suppress_messages { migration.up }
  end
end
