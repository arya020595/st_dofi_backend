# One fishing gear license registered for a company. CompanyProfile holds a copy of the newest one; these rows are the
# history, and decide which license the fisherman sees (CompanyProfile#current_fishing_gear_license).
class FishingGearLicense < ApplicationRecord
  TIME_ZONE = "Asia/Brunei".freeze
  DETAILS = %i[license_no issue_date expiry_date].freeze

  belongs_to :company_profile

  audited

  validates(*DETAILS, presence: true)

  scope :expired, -> { where(expiry_date: ...today) }

  # The app runs in UTC, but a license expires at midnight in Brunei.
  def self.today = Time.current.in_time_zone(TIME_ZONE).to_date

  def self.ransackable_attributes(_auth_object = nil)
    %w[id license_no issue_date expiry_date created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  # Still valid on the expiry date itself.
  def expired? = expiry_date < self.class.today
end

# == Schema Information
#
# Table name: fishing_gear_licenses
# Database name: primary
#
#  id                 :uuid             not null, primary key
#  expiry_date        :date             not null
#  issue_date         :date             not null
#  license_no         :string           not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_profile_id :uuid             not null
#
# Indexes
#
#  index_fishing_gear_licenses_on_company_profile_id  (company_profile_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_profile_id => company_profiles.id)
#
