class CompanyProfile < ApplicationRecord
  include Discard::Model

  # Small-Scale (Full-Time) and (Part-Time) profiles are still officer-profiled via
  # POST /api/v1/admin/company_profiles like any other type — they just
  # represent one person rather than a company, so they're profiled with only an Owner
  # CompanyProfileContact (the fisherman themselves) and no company-shape fields. Company-shape
  # fields (company_name, district, fisherman_card_no, ...) stay optional for these
  # types rather than validating for data that path doesn't collect — see CLAUDE.md "don't
  # validate for scenarios that can't happen."
  INDIVIDUAL_REGISTRATION_TYPES = ["Small - Scale (Full-Time)", "Small - Scale (Part-Time)"].freeze

  # Where the newest fishing gear license is kept here. fisherman_card_no is the "Fishing Gear License No.": an old name
  # the profile endpoints still use.
  FISHING_GEAR_LICENSE_COLUMNS = { license_no: :fisherman_card_no, issue_date: :issue_date,
                                   expiry_date: :license_expiry_date }.freeze

  has_many :users, dependent: :nullify
  has_many :contacts, class_name: "CompanyProfileContact", dependent: :restrict_with_error
  has_many :companies_vessels, dependent: :restrict_with_error
  has_many :companies_crews, dependent: :restrict_with_error
  has_many :companies_fishing_gears, dependent: :restrict_with_error
  has_many :companies_documents, dependent: :restrict_with_error
  has_many :fishing_gear_licenses, dependent: :destroy
  has_many :manifests, dependent: :restrict_with_error
  has_many :roles, dependent: :restrict_with_error

  validates :registration_type, presence: true
  validates :company_name, :company_address, :contact_no, :district, :mukim, :village,
            presence: true, unless: :individual?
  validates(*FISHING_GEAR_LICENSE_COLUMNS.values, presence: true, if: :fishing_gear_license_required?)
  # Only when they change: a profile whose license has expired must stay editable.
  validate :license_expiry_date_not_past, :license_expiry_date_after_previous, if: :license_expiry_date_changed?
  validate :license_expiry_date_not_before_issue_date, if: :fishing_gear_license_changed?

  # Keeps the newest FishingGearLicense equal to the columns here, whoever saves them.
  after_save :record_fishing_gear_license, if: :fishing_gear_license_saved?

  def individual? = INDIVIDUAL_REGISTRATION_TYPES.include?(registration_type)

  # The Status column of the profiling list: incomplete (a required profiling tab is still empty), required_approval
  # (every tab filled, not everything approved yet) or approved. Both inputs are kept by
  # CompanyProfiles::SyncApprovalStatus. approved is checked first because a profile approved before the completeness
  # rule may still have an empty tab.
  def profiling_status
    return "approved" if approval_status == "approved"

    profiling_complete? ? "required_approval" : "incomplete"
  end

  # The newest license registered, which may still be waiting for the current one to expire.
  def fishing_gear_license_details = FISHING_GEAR_LICENSE_COLUMNS.transform_values { self[it] }

  # Takes a hash or params with FishingGearLicense::DETAILS; a missing one is cleared.
  def fishing_gear_license_details=(details)
    FISHING_GEAR_LICENSE_COLUMNS.each { |name, column| self[column] = details[name] }
  end

  # The license in force today, the one the fisherman sees: a renewal takes over once the previous license has expired.
  def current_fishing_gear_license
    licenses = fishing_gear_licenses.sort_by(&:created_at)
    licenses.find { |license| !license.expired? } || licenses.last
  end

  def latest_fishing_gear_license = fishing_gear_licenses.max_by(&:created_at)
  def fishing_gear_license_renewal_pending? = current_fishing_gear_license != latest_fishing_gear_license

  def self.ransackable_attributes(_auth_object = nil)
    %w[id profile_number dofi_registration_no registration_type company_name rocbn_no
       approval_status discarded_at created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[contacts]
  end

  def owner_contact = contacts.kept.find_by(designation: "Owner")
  def admin_contact = contacts.kept.find_by(designation: "Admin")

  private

  # Optional for an individual until one is recorded: from then on it can be corrected, not removed.
  def fishing_gear_license_required? = !individual? || fishing_gear_licenses.exists?

  def fishing_gear_license_changed? = FISHING_GEAR_LICENSE_COLUMNS.values.any? { attribute_changed?(it) }
  def fishing_gear_license_saved? = FISHING_GEAR_LICENSE_COLUMNS.values.any? { saved_change_to_attribute?(it) }

  # An edit corrects the newest license. A renewal has added its own row by now (FishingGearLicenses::Renew).
  def record_fishing_gear_license
    details = fishing_gear_license_details
    return if details.values.any?(&:blank?)

    license = latest_fishing_gear_license
    license ? license.update!(details) : fishing_gear_licenses.create!(details)
  end

  def license_expiry_date_not_past
    return if license_expiry_date.nil? || license_expiry_date >= FishingGearLicense.today

    errors.add(:license_expiry_date, "can't be before today")
  end

  def license_expiry_date_after_previous
    previous_date = latest_fishing_gear_license&.previous_expiry_date
    return if license_expiry_date.nil? || previous_date.nil? || license_expiry_date > previous_date

    errors.add(:license_expiry_date, FishingGearLicense::NOT_AFTER_PREVIOUS)
  end

  def license_expiry_date_not_before_issue_date
    return if license_expiry_date.nil? || issue_date.nil? || license_expiry_date >= issue_date

    errors.add(:license_expiry_date, "can't be before the issue date")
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
