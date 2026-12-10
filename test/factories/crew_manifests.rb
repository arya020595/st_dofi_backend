FactoryBot.define do
  factory :crew_manifest do
    manifest
    sequence(:crew_name) { |n| "Crew Member #{n}" }
    employment_type { "employment" }
    sequence(:ic_number) { |n| "01-#{format('%06d', n)}" }

    trait :pvv do
      employment_type { "pvv" }
      ic_number { nil }
      sequence(:passport_number) { |n| "P#{format('%07d', n)}" }
      passport_expiry_date { 1.year.from_now.to_date }
    end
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
