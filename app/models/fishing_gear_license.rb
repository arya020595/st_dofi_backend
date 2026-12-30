# One fishing gear license registered for a company. CompanyProfile holds a copy of the newest one; these rows are the
# history, and decide which license the fisherman sees (CompanyProfile#current_fishing_gear_license).
class FishingGearLicense < ApplicationRecord
  TIME_ZONE = "Asia/Brunei".freeze
  DETAILS = %i[license_no issue_date expiry_date].freeze
  NOT_AFTER_PREVIOUS = "must be later than the previous license's expiry date".freeze

  belongs_to :company_profile

  audited

  validates(*DETAILS, presence: true)
  validate :expiry_date_not_before_issue_date
  # Licenses take over from each other by expiry date, so a correction must keep them in order.
  validate :expiry_date_between_neighbours, on: :update, if: :expiry_date_changed?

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

  def previous_expiry_date = siblings.where(created_at: ...created_at).maximum(:expiry_date)
  def next_expiry_date = siblings.where("created_at > ?", created_at).minimum(:expiry_date)

  private

  def siblings = self.class.where(company_profile_id:)

  def expiry_date_not_before_issue_date
    return if expiry_date.nil? || issue_date.nil? || expiry_date >= issue_date

    errors.add(:expiry_date, "can't be before the issue date")
  end

  def expiry_date_between_neighbours
    return if expiry_date.nil?

    previous_date = previous_expiry_date
    next_date = next_expiry_date
    errors.add(:expiry_date, NOT_AFTER_PREVIOUS) if previous_date && expiry_date <= previous_date
    return if next_date.nil? || expiry_date < next_date

    errors.add(:expiry_date, "must be earlier than the next license's expiry date")
  end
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
