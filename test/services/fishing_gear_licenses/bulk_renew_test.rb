require "test_helper"

class FishingGearLicenses::BulkRenewTest < ActiveSupport::TestCase
  setup do
    @company = create(:company_profile, rocbn_no: "RC-1")
    create(:company_profile_contact, company_profile: @company, designation: "Owner", ic_no: "01-100001")
    @individual = create(:company_profile, :individual)
    create(:company_profile_contact, company_profile: @individual, designation: "Owner", ic_no: "01-100002")
  end

  test "finds companies by ROCBN number and individuals by their owner's IC number, however it is written" do
    report = bulk_renew([row(rocbn_no: " RC-1 "), row(owner_ic_no: "01100002")])

    assert_equal [2, 0, []], report.values_at(:renewed_count, :failed_count, :failed_rows)
    assert_equal(%w[FGL-NEW FGL-NEW], [@company, @individual].map { it.reload.fisherman_card_no })
  end

  test "the ROCBN number wins when both are sent" do
    bulk_renew([row(rocbn_no: "RC-1", owner_ic_no: "01-100002")])

    assert_equal(["FGL-NEW", nil], [@company, @individual].map { it.reload.fisherman_card_no })
  end

  test "saves the good rows, and only the failed ones need importing again" do
    wrong = row(owner_ic_no: "01-100002", license_no: "")
    report = bulk_renew([row(rocbn_no: "RC-1"), wrong])
    failed = report[:failed_rows].sole

    assert_equal "FGL-NEW", @company.reload.fisherman_card_no
    assert_equal({ row_index: 1, rocbn_no: nil, **wrong, errors: ["Fishing Gear License No. can't be blank"] }, failed)
    assert_equal 1, bulk_renew([failed.merge(license_no: "FGL-FIXED")])[:renewed_count]
  end

  test "importing the same sheet twice skips what is already saved" do
    rows = [row(rocbn_no: "RC-1")]
    bulk_renew(rows)

    assert_no_difference(["FishingGearLicense.count", "Audited::Audit.count"]) do
      assert_equal({ renewed_count: 0, skipped_count: 1, failed_count: 0, failed_rows: [] }, bulk_renew(rows))
    end
  end

  test "check_only gives the same report and saves nothing" do
    rows = [row(rocbn_no: "RC-1"), row(rocbn_no: "RC-NONE")]
    checked = nil

    assert_no_difference(["FishingGearLicense.count", "Audited::Audit.count"]) do
      checked = bulk_renew(rows, check_only: true)
    end
    assert_not_equal "FGL-NEW", @company.reload.fisherman_card_no
    assert_equal bulk_renew(rows), checked
  end

  test "a row must lead to exactly one profile" do
    create_list(:company_profile, 2, rocbn_no: "RC-TWICE")

    assert_equal ["A ROCBN No. or an owner IC No. is required"], errors_for(row)
    assert_equal ["No company profile was found with this ROCBN No."], errors_for(row(rocbn_no: "RC-NONE"))
    assert_equal ["More than one company profile has this ROCBN No."], errors_for(row(rocbn_no: "RC-TWICE"))
  end

  test "ignores the IC number of an admin or a removed owner" do
    create(:company_profile_contact, company_profile: @individual, designation: "Admin", ic_no: "01-100003")
    create(:company_profile_contact, company_profile: @individual, designation: "Owner", ic_no: "01-100004").discard!

    %w[01-100003 01-100004].each do |ic_no|
      assert_equal ["No company profile was found with this owner IC No."], errors_for(row(owner_ic_no: ic_no))
    end
  end

  test "refuses every row about the same profile, even when they find it differently" do
    report = bulk_renew([row(rocbn_no: "RC-1"), row(owner_ic_no: "01-100001")])

    assert_equal [0, 1], report[:failed_rows].pluck(:row_index)
    assert_not_equal "FGL-NEW", @company.reload.fisherman_card_no
  end

  test "only reaches profiles in the scope" do
    assert_equal 1, bulk_renew([row(rocbn_no: "RC-1")], scope: CompanyProfile.none)[:failed_count]
  end

  private

  def bulk_renew(rows, scope: CompanyProfile.kept, **)
    FishingGearLicenses::BulkRenew.call(rows, scope:, **).value!
  end

  def errors_for(row) = bulk_renew([row])[:failed_rows].sole[:errors]

  def row(**overrides)
    { license_no: "FGL-NEW", issue_date: 7.months.from_now.to_date.iso8601,
      expiry_date: 19.months.from_now.to_date.iso8601, **overrides }
  end
end
