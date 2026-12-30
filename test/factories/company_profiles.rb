FactoryBot.define do
  factory :company_profile do
    registration_type { "Commercial" }
    company_name { "Azri Fish Sdn Bhd" }
    company_address { "Spg 10, Pantai Serasa, Mukim Serasa" }
    rocbn_no { "RC20390923" }
    contact_no { "71111111" }
    district { "Brunei - Muara" }
    mukim { "Serasa" }
    village { "Kapok" }
    sequence(:fisherman_card_no) { |n| "R-2026-#{format('%06d', n)}" }
    issue_date { 6.months.ago.to_date }
    license_expiry_date { 6.months.from_now.to_date }
    worker_quota { 34 }

    trait :individual do
      registration_type { "Small - Scale (Full-Time)" }
      company_name { nil }
      company_address { nil }
      rocbn_no { nil }
      contact_no { nil }
      district { nil }
      mukim { nil }
      village { nil }
      fisherman_card_no { nil }
      issue_date { nil }
      license_expiry_date { nil }
    end

    trait :part_time do
      individual
      registration_type { "Small - Scale (Part-Time)" }
    end
  end
end

# == Schema Information
#
# Table name: company_profiles
# Database name: primary
#
#  id                   :uuid             not null, primary key
#  amendment_remarks    :text
#  approval_status      :string           default("pending"), not null
#  approved_at          :datetime
#  approved_by          :uuid
#  company_address      :text
#  company_name         :string
#  contact_no           :string
#  date_approval        :date
#  designation          :string
#  discarded_at         :datetime
#  district             :string
#  dofi_registration_no :string
#  entity_user_count    :integer          default(0), not null
#  fisherman_card_no    :string
#  full_address         :string
#  full_name            :string
#  gender               :string
#  ic_colour            :string
#  ic_no                :string
#  issue_date           :date
#  license_expiry_date  :date
#  logo_url             :string
#  mailing_address      :text
#  mukim                :string
#  profile_number       :string           not null
#  profiling_complete   :boolean          default(FALSE), not null
#  registration_type    :string           not null
#  rocbn_no             :string
#  village              :string
#  worker_quota         :integer          default(0), not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#
# Indexes
#
#  index_company_profiles_on_approval_status  (approval_status)
#  index_company_profiles_on_approved_by      (approved_by)
#  index_company_profiles_on_discarded_at     (discarded_at)
#  index_company_profiles_on_ic_no            (ic_no)
#  index_company_profiles_on_profile_number   (profile_number) UNIQUE
#  index_company_profiles_on_rocbn_no         (rocbn_no)
#
# Foreign Keys
#
#  fk_rails_...  (approved_by => users.id)
#
