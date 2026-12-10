require "test_helper"

class CrewManifestTest < ActiveSupport::TestCase
  test "defaults to the employment type" do
    assert_equal "employment", CrewManifest.new.employment_type
  end

  test "factory builds a valid employment crew and a valid pvv crew" do
    assert_predicate build(:crew_manifest), :valid?
    assert_predicate build(:crew_manifest, :pvv), :valid?
  end

  test "employment requires an IC number" do
    crew = build(:crew_manifest, ic_number: nil)

    assert_not crew.valid?
    assert_includes crew.errors[:ic_number], "can't be blank"
  end

  test "employment does not require passport details" do
    assert_predicate build(:crew_manifest, passport_number: nil, passport_expiry_date: nil), :valid?
  end

  test "pvv does not require an IC number" do
    assert_predicate build(:crew_manifest, :pvv, ic_number: nil), :valid?
  end

  test "pvv requires a passport number and a passport expiry date" do
    crew = build(:crew_manifest, :pvv, passport_number: nil, passport_expiry_date: nil)

    assert_not crew.valid?
    assert_includes crew.errors[:passport_number], "can't be blank"
    assert_includes crew.errors[:passport_expiry_date], "can't be blank"
  end

  test "pvv rejects a passport that is already expired or expires today" do
    [Date.current - 1.day, Date.current].each do |date|
      crew = build(:crew_manifest, :pvv, passport_expiry_date: date)

      assert_not crew.valid?
      assert_includes crew.errors[:passport_expiry_date], "must be in the future"
    end
  end

  test "rejects an unknown employment type" do
    crew = build(:crew_manifest, employment_type: "freelance")

    assert_not crew.valid?
    assert_predicate crew.errors[:employment_type], :present?
  end
end

# == Schema Information
#
# Table name: crew_manifests
# Database name: primary
#
#  id                   :uuid             not null, primary key
#  crew_name            :string
#  date_of_birth        :date
#  employment_type      :string           default("employment"), not null
#  ic_number            :string
#  nationality          :string
#  passport_expiry_date :date
#  passport_number      :string
#  position             :string
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  companies_crew_id    :uuid
#  manifest_id          :uuid             not null
#
# Indexes
#
#  index_crew_manifests_on_companies_crew_id  (companies_crew_id)
#  index_crew_manifests_on_manifest_id        (manifest_id)
#
# Foreign Keys
#
#  fk_rails_...  (companies_crew_id => companies_crews.id)
#  fk_rails_...  (manifest_id => manifests.id)
#
