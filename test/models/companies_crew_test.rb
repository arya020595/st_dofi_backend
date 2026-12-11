require "test_helper"

class CompaniesCrewTest < ActiveSupport::TestCase
  test "PVV requires passport and visa expiry but not IC" do # rubocop:disable Minitest/MultipleAssertions
    crew = build(:companies_crew, employment_type: "pvv", ic_number: nil, passport_number: "P123",
                                  visa_expiry_date: Date.new(2028, 12, 31))

    assert_predicate crew, :valid?
    crew.passport_number = nil
    crew.visa_expiry_date = nil

    assert_not crew.valid?
    assert_includes crew.errors.attribute_names, :passport_number
    assert_includes crew.errors.attribute_names, :visa_expiry_date
    assert_not_includes crew.errors.attribute_names, :ic_number
  end

  test "employment remains the default and requires IC" do
    crew = build(:companies_crew, ic_number: nil)

    assert_equal "employment", crew.employment_type
    assert_not crew.valid?
    assert_includes crew.errors.attribute_names, :ic_number
  end

  test "approve! transitions pending to approved" do
    crew = create(:companies_crew)

    crew.approve!

    assert_equal "approved", crew.approval_status
  end

  test "request_amendment! then resubmit! cycles back to pending" do
    crew = create(:companies_crew)

    crew.request_amendment!(remarks: "IC number invalid")

    assert_equal "amendment_required", crew.approval_status

    crew.resubmit!

    assert_equal "pending", crew.approval_status
  end

  test "is invalid without a required field" do
    %i[crew_name date_of_birth ic_number nationality position gender foreign_worker_license_no
       foreign_worker_license_start_date foreign_worker_license_end_date].each do |field|
      crew = build(:companies_crew, field => nil)

      assert_not crew.valid?, "expected crew without #{field} to be invalid"
      assert_includes crew.errors.attribute_names, field
    end
  end

  test "is invalid with a position outside the Fisherman category" do
    crew = build(:companies_crew, position: create(:position, category: "Jetty Manager"))

    assert_not crew.valid?
    assert_includes crew.errors.attribute_names, :position
  end

  test "does not require foreign worker licence fields for a local citizen" do
    Nationality.create!(code: "BN", name: "Bruneian", is_local_citizenship: true)
    crew = build(:companies_crew, nationality: "Bruneian", foreign_worker_license_no: nil,
                                  foreign_worker_license_start_date: nil, foreign_worker_license_end_date: nil)

    assert_predicate crew, :valid?
  end

  test "requires foreign worker licence fields for a non-local citizen" do
    Nationality.create!(code: "MY", name: "Malaysian", is_local_citizenship: false)
    crew = build(:companies_crew, nationality: "Malaysian", foreign_worker_license_no: nil,
                                  foreign_worker_license_start_date: nil, foreign_worker_license_end_date: nil)

    assert_not crew.valid?
    assert_includes crew.errors.attribute_names, :foreign_worker_license_no
  end

  test "defaults to active status" do
    crew = create(:companies_crew)

    assert_equal "active", crew.status
  end

  test "is invalid with a status outside the allowed list" do
    crew = build(:companies_crew, status: "suspended")

    assert_not crew.valid?
    assert_includes crew.errors.attribute_names, :status
  end
end

# == Schema Information
#
# Table name: companies_crews
# Database name: primary
#
#  id                                :uuid             not null, primary key
#  amendment_remarks                 :text
#  approval_status                   :string           default("pending"), not null
#  approved_at                       :datetime
#  crew_name                         :string           not null
#  date_of_birth                     :date
#  discarded_at                      :datetime
#  employment_type                   :string           default("employment"), not null
#  foreign_worker_license_end_date   :date
#  foreign_worker_license_no         :string
#  foreign_worker_license_start_date :date
#  gender                            :string
#  ic_number                         :string
#  nationality                       :string
#  passport_number                   :string
#  status                            :string           default("active"), not null
#  visa_expiry_date                  :date
#  created_at                        :datetime         not null
#  updated_at                        :datetime         not null
#  approved_by_id                    :uuid
#  company_profile_id                :uuid             not null
#  position_id                       :uuid
#
# Indexes
#
#  index_companies_crews_on_approval_status     (approval_status)
#  index_companies_crews_on_approved_by_id      (approved_by_id)
#  index_companies_crews_on_company_profile_id  (company_profile_id)
#  index_companies_crews_on_discarded_at        (discarded_at)
#  index_companies_crews_on_position_id         (position_id)
#  index_companies_crews_on_status              (status)
#
# Foreign Keys
#
#  fk_rails_...  (approved_by_id => users.id)
#  fk_rails_...  (company_profile_id => company_profiles.id)
#  fk_rails_...  (position_id => positions.id)
#
