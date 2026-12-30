FactoryBot.define do
  factory :fishing_gear_license do
    company_profile
    sequence(:license_no) { |n| "FGL-#{format('%06d', n)}" }
    issue_date { 2.years.ago.to_date }
    expiry_date { 1.year.ago.to_date }
  end
end
