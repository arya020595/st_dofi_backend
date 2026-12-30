require "test_helper"

module FishingGearLicenses
  class CorrectTest < ActiveSupport::TestCase
    setup do
      @profile = create(:company_profile, issue_date: Date.current, license_expiry_date: 6.months.from_now).reload
      @current = @profile.latest_fishing_gear_license
      @waiting = Renew.call(@profile, license_no: "NEXT", issue_date: 7.months.from_now.to_date,
                                      expiry_date: 18.months.from_now.to_date).value!
    end

    test "corrects the license in force and leaves the waiting one alone" do
      assert_no_difference("FishingGearLicense.count") { Correct.call(@current, license_no: "FIXED").value! }

      assert_equal "FIXED", @profile.reload.current_fishing_gear_license.license_no
      assert_equal %w[NEXT NEXT], [@profile.fisherman_card_no, @waiting.reload.license_no]
    end

    test "corrects the newest license together with the profile's copy" do
      assert_equal "FIXED", Correct.call(@waiting, license_no: "FIXED").value!.license_no
      assert_equal "FIXED", @profile.reload.fisherman_card_no
    end

    test "corrects an expired license" do
      travel_to 7.months.from_now do
        assert_predicate Correct.call(@current, expiry_date: @current.expiry_date - 1), :success?
      end
    end

    test "keeps the licenses in order of expiry date" do
      too_late = Correct.call(@current, expiry_date: @waiting.expiry_date)
      @current.reload
      too_early = Correct.call(@waiting, issue_date: @current.issue_date, expiry_date: @current.expiry_date)

      assert_equal ["Fishing Gear License Expiry Date must be earlier than the next license's expiry date"],
                   too_late.failure.errors.full_messages
      assert_equal ["Fishing Gear License Expiry Date must be later than the previous license's expiry date"],
                   too_early.failure.errors.full_messages
    end

    test "refuses a blank number and an expiry date before the issue date" do
      result = Correct.call(@current, license_no: "", expiry_date: @current.issue_date - 1)

      assert_equal ["Fishing Gear License No. can't be blank",
                    "Fishing Gear License Expiry Date can't be before the issue date"],
                   result.failure.errors.full_messages
    end
  end
end
