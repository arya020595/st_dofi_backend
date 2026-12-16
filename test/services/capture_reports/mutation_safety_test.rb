require "test_helper"

class CaptureReports::MutationSafetyTest < ActiveSupport::TestCase
  setup do
    @report = create(:capture_report)
    @gear = create(:fishing_gear_detail, capture_report: @report, quantity: 2)
    @fish = create(:fish_capture_detail, capture_report: @report, fishing_gear_detail: @gear)
    @stale_report = CaptureReport.find(@report.id)
    CaptureReports::Verify.call(@report, actor: nil).value!
  end

  test "stale report cannot change verified content" do
    assert_predicate CaptureReports::Update.call(@stale_report, zone_area: "Changed"), :failure?
    assert_nil @report.reload.zone_area
  end

  test "stale report cannot create fish details" do
    result = FishCaptureDetails::Create.call(@stale_report, fish_attributes)

    assert_predicate result, :failure?
    assert_equal 1, @report.fish_capture_details.count
  end

  test "stale report cannot create gear details" do
    assert_predicate FishingGearDetails::Create.call(@stale_report, name: "Changed"), :failure?
    assert_equal 1, @report.fishing_gear_details.count
  end

  test "verified fish details cannot be updated" do
    assert_predicate FishCaptureDetails::Update.call(@fish, amount_captured_kg: 99), :failure?
    assert_equal BigDecimal("5"), @fish.reload.amount_captured_kg
  end

  test "verified gear details cannot be updated" do
    assert_predicate FishingGearDetails::Update.call(@gear, quantity: 99), :failure?
    assert_equal 2, @gear.reload.quantity
  end

  test "verified fish details cannot be destroyed" do
    assert_predicate FishCaptureDetails::Destroy.call(@fish), :failure?
    assert FishCaptureDetail.exists?(@fish.id)
  end

  test "verified gear details cannot be destroyed including their dependent catches" do
    assert_predicate FishingGearDetails::Destroy.call(@gear), :failure?
    assert FishCaptureDetail.exists?(@fish.id)
    assert FishingGearDetail.exists?(@gear.id)
  end

  test "bulk sync retains per-row failures without inserting or updating verified content" do
    new_id = SecureRandom.uuid
    result = FishCaptureDetails::BulkSync.call(@stale_report,
                                               [fish_attributes.merge(id: @fish.id, amount_captured_kg: 99),
                                                fish_attributes.merge(id: new_id)])

    assert_equal %w[fail fail], result.value!.pluck(:status)
    assert_equal [@fish.id, new_id], result.value!.pluck(:id)
    assert_equal [1, BigDecimal("5")], [@report.fish_capture_details.count, @fish.reload.amount_captured_kg]
  end

  test "stale report cannot request amendment after verification" do
    assert_predicate CaptureReports::RequestAmendment.call(@stale_report, actor: nil, remarks: "Changed"), :failure?
    assert_equal "verified", @report.reload.capture_report_status
  end

  test "small-scale report stays editable at sea although it is already verified" do
    report, gear, fish = small_scale_report

    results = [CaptureReports::Update.call(report, zone_area: "Changed"),
               FishingGearDetails::Create.call(report, name: "Hook"),
               FishingGearDetails::Update.call(gear, quantity: 9),
               FishCaptureDetails::Update.call(fish, amount_captured_kg: 99),
               FishCaptureDetails::Destroy.call(fish)]

    assert results.all?(&:success?)
    assert_equal %w[verified Changed], report.reload.values_at(:capture_report_status, :zone_area)
  end

  test "small-scale report is final once the manifest completes" do
    report, gear, fish = small_scale_report
    Manifests::SubmitPortIn.call(report.manifest, actor: nil).value!

    results = [CaptureReports::Update.call(report, zone_area: "Changed"),
               FishingGearDetails::Update.call(gear, quantity: 9),
               FishCaptureDetails::Update.call(fish, amount_captured_kg: 99)]

    assert results.all?(&:failure?)
    assert_nil report.reload.zone_area
  end

  test "officers cannot verify or send back a small-scale report" do
    report, = small_scale_report

    assert_predicate CaptureReports::Verify.call(report, actor: nil), :failure?
    assert_predicate CaptureReports::RequestAmendment.call(report, actor: nil, remarks: "Changed"), :failure?
  end

  private

  def small_scale_report
    manifest = create(:manifest, :small_scale)
    Manifests::SubmitPortOut.call(manifest, actor: nil).value!
    report = CaptureReports::Create.call(manifest, {}).value!
    gear = create(:fishing_gear_detail, capture_report: report, quantity: 2)
    [report, gear, create(:fish_capture_detail, capture_report: report, fishing_gear_detail: gear)]
  end

  def fish_attributes
    { dictionary_id: @fish.dictionary_id, fishing_gear_detail_id: @gear.id,
      price_per_kg: 10, amount_captured_kg: 5 }
  end
end
