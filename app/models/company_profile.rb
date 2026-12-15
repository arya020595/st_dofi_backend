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

  has_many :users, dependent: :nullify
  has_many :contacts, class_name: "CompanyProfileContact", dependent: :restrict_with_error
  has_many :companies_vessels, dependent: :restrict_with_error
  has_many :companies_crews, dependent: :restrict_with_error
  has_many :companies_fishing_gears, dependent: :restrict_with_error
  has_many :companies_documents, dependent: :restrict_with_error
  has_many :manifests, dependent: :restrict_with_error
  has_many :roles, dependent: :restrict_with_error

  validates :registration_type, presence: true
  validates :company_name, :company_address, :contact_no, :district, :mukim, :village,
            :fisherman_card_no, :issue_date, :license_expiry_date,
            presence: true, unless: :individual?

  def individual? = INDIVIDUAL_REGISTRATION_TYPES.include?(registration_type)

  # The Status column of the profiling list: incomplete (a required profiling tab is still empty), required_approval
  # (every tab filled, not everything approved yet) or approved. Both inputs are kept by
  # CompanyProfiles::SyncApprovalStatus. approved is checked first because a profile approved before the completeness
  # rule may still have an empty tab.
  def profiling_status
    return "approved" if approval_status == "approved"

    profiling_complete? ? "required_approval" : "incomplete"
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[id profile_number dofi_registration_no registration_type company_name rocbn_no
       approval_status discarded_at created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[contacts]
  end

  def owner_contact = contacts.kept.find_by(designation: "Owner")
  def admin_contact = contacts.kept.find_by(designation: "Admin")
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
