class User < ApplicationRecord
  include Devise::JWT::RevocationStrategies::JTIMatcher
  include Discard::Model

  devise :database_authenticatable, :jwt_authenticatable, :validatable,
         jwt_revocation_strategy: self

  belongs_to :role, optional: true
  belongs_to :company_profile, optional: true
  belongs_to :company_profile_contact, optional: true
  belongs_to :created_by, class_name: "User", optional: true, inverse_of: false
  has_many :notifications, dependent: :delete_all

  include AASM
  include User::FishermanLifecycle
  include User::EntityUserCounting

  audited only: %i[
    name ic_number normalized_ic_number status fisherman_status provisioning_source claimed_at
    brunei_id_verified_at created_by_id company_profile_id company_profile_contact_id role_id discarded_at
  ]

  VALID_LOCALES = %w[en ms].freeze
  VALID_REGISTRATION_TYPES = ["Commercial", "Small-Scale (Company)", "Small - Scale (Full-Time)",
                              "Small - Scale (Part-Time)"].freeze
  USERNAME_PREFIX = "MPRT".freeze

  aasm column: :status do
    state :active, initial: true
    state :inactive
    state :suspended

    event :deactivate do
      transitions from: %i[active suspended], to: :inactive
    end

    event :suspend do
      transitions from: %i[active inactive], to: :suspended
    end

    event :reactivate do
      transitions from: %i[inactive suspended], to: :active
    end
  end

  # Internal staff (DoFi Officer and custom DoFi roles): their sign-in is always delegated to Active Directory,
  # as opposed to Jetty Managers and Fishermen, who use BruneiID. See Authentication::OfficerLogin.
  scope :directory_managed, -> { where(role_id: Role.directory_managed) }

  # Access is refused for these states on every request (Devise's activatable hook runs for the JWT strategy too).
  ACCESS_DENIED_STATUSES = %w[inactive suspended revoked].freeze

  before_validation :normalize_ic_number
  before_save :revoke_tokens, if: :token_revocation_needed?

  validates :name, presence: true
  validates :preferred_locale, inclusion: { in: VALID_LOCALES }
  validates :normalized_ic_number, uniqueness: { conditions: -> { where(discarded_at: nil) } }, allow_nil: true
  validates :employee_id, uniqueness: true, allow_nil: true
  validates :username, uniqueness: true, allow_nil: true
  validates :ic_number, :unit, :position, presence: true, if: :jetty_manager?
  validates :ic_number, presence: true, if: :fisherman?
  validates :registration_type, inclusion: { in: VALID_REGISTRATION_TYPES }, if: :fisherman?
  validates :position, :unit, :username, presence: true, if: :officer?

  def permission?(code)
    return false unless role

    role.permissions.exists?(code: code)
  end

  # officer?/jetty_manager? stay narrow (kind-based) — "is this literally the one canonical
  # singleton row." fisherman?/dofi_officer_platform? are broad (platform_scope-based) — "is this
  # user's role anywhere on this platform," true for every company's Owner/custom role too, not just
  # a single fixed row. See Role's own kind vs platform_scope comment for the full rationale.
  # Not redundant: db/seeds/roles.rb seeds DoFi Officer and Jetty Manager with the *same*
  # platform_scope ("dofi_officer") — kind is the only column that tells them apart. That's why
  # fins_governed_jetty_manager? (below) and ExternalUserPolicy::JettyManagerScope key off kind, and
  # why every Users::*Registration service re-checks it — swapping either to dofi_officer_platform?
  # would let a DoFi Officer's own account flow through the Jetty-Manager-only deactivate/reactivate.
  def jetty_manager? = role&.kind == Role::JETTY_MANAGER
  def officer? = role&.kind == Role::DOFI_OFFICER
  def fisherman? = role&.fisherman_platform? || false
  def dofi_officer_platform? = role&.dofi_officer_platform? || false
  def fins_governed_jetty_manager? = kept? && jetty_manager?

  def directory_managed? = role&.directory_managed? || false

  # Staff have no DoFi password: none is required or stored, and whatever Devise's own lookup finds, a local
  # password is never accepted, so the directory is the only way in. The same goes for a user not yet given a role
  # (Add User allows that): there is nothing to sign in with until the role makes them staff.
  def password_required? = role.present? && !directory_managed? && super

  def valid_password?(password)
    return false if directory_managed?

    super
  end

  # Devise calls this on every authenticated request, JWT included, so a deactivated, suspended, revoked or
  # discarded user is refused even with a token issued earlier. The reply is the generic invalid-credentials one.
  def active_for_authentication? = super && kept? && ACCESS_DENIED_STATUSES.exclude?(lifecycle_status)
  def inactive_message = :invalid

  # What every screen shows as "the" status. A fisherman has two switches: users.status, the company's own
  # (Account Management > Assigned Users), and fisherman_status, the claim lifecycle DoFi governs. The account is
  # only as active as the weaker of the two, so the claim lifecycle shows through only while the company switch is on.
  def lifecycle_status
    return status unless status == "active" && fisherman? && fisherman_status.present?

    fisherman_status
  end

  # No role in this system requires a real email: DoFi Officers authenticate by `username`,
  # Fisherman/Jetty Manager via BruneiID QR re-scan. `email` stays as an optional legacy/contact
  # field (the seeded admin
  # still has one) but is never required; email_changed? still gates Devise's format/uniqueness
  # checks so a *provided* email is still validated when one is set.
  def email_required? = false
  def email_changed? = brunei_id_verified_at.blank? && super

  # Adds a "login" or "logout" row to the audit trail. Audited fills in the IP address and the request id.
  def record_activity!(action) = audits.create!(action: action, user: self, audited_changes: {})

  def self.ransackable_attributes(_auth_object = nil)
    %w[id name email employee_id status fisherman_status normalized_ic_number preferred_locale unit position contact_no
       role_id doft_registration_no ic_number registration_type username discarded_at created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  private

  # Overrides AASM's after_initialize hook, which enters every state machine's initial state whenever
  # its column is blank, including on rows loaded from the database. For the fisherman machine
  # that stamped a fisherman_status onto DoFi Officers and Jetty Managers and left freshly loaded rows
  # dirty, so the lifecycle services' `with_lock` raised. Fishermen always get an explicit status from
  # Fisherman::ProvisionUser, so only the account-status machine (users.status) keeps this default.
  def aasm_ensure_initial_state
    aasm(:default).enter_initial_state if aasm_column_is_blank?(:default)
  end

  # Reuses JTIMatcher: replacing the jti invalidates every token issued before, and re-enabling the account does
  # not bring them back. Sign-out already does this through devise-jwt's revocation, so it is not repeated here.
  def revoke_tokens = self.jti = self.class.generate_jti

  # Access removed (denied now, and the status/discard just changed), or the sign-in identity itself changed.
  # Ordinary profile edits (name, position, unit, contact, email, locale) do neither. A new record gets its
  # jti from JTIMatcher.
  def token_revocation_needed?
    return false if new_record?

    username_changed = will_save_change_to_username?
    access_changed = will_save_change_to_status? || will_save_change_to_fisherman_status? ||
                     will_save_change_to_discarded_at?
    username_changed || (access_changed && !active_for_authentication?)
  end

  def normalize_ic_number
    self.normalized_ic_number = IcNumbers::Normalize.call(ic_number).presence if will_save_change_to_ic_number?
  end
end

# == Schema Information
#
# Table name: users
# Database name: primary
#
#  id                         :uuid             not null, primary key
#  brunei_id_verified_at      :datetime
#  claimed_at                 :datetime
#  contact_no                 :string
#  designation                :string
#  discarded_at               :datetime
#  doft_registration_no       :string
#  email                      :string           default(""), not null
#  encrypted_password         :string           default(""), not null
#  fisherman_status           :string
#  ic_number                  :string
#  jti                        :string           not null
#  name                       :string           not null
#  normalized_ic_number       :string
#  position                   :string
#  preferred_locale           :string           default("en"), not null
#  provisioning_source        :string
#  registration_type          :string
#  remember_created_at        :datetime
#  reset_password_sent_at     :datetime
#  reset_password_token       :string
#  status                     :string           default("active"), not null
#  terms_accepted_at          :datetime
#  unit                       :string
#  username                   :string
#  created_at                 :datetime         not null
#  updated_at                 :datetime         not null
#  company_profile_contact_id :uuid
#  company_profile_id         :uuid
#  created_by_id              :uuid
#  employee_id                :string
#  role_id                    :uuid
#
# Indexes
#
#  index_users_on_company_profile_contact_id              (company_profile_contact_id)
#  index_users_on_company_profile_contact_id_kept_unique  (company_profile_contact_id) UNIQUE WHERE ((company_profile_contact_id IS NOT NULL) AND (discarded_at IS NULL))
#  index_users_on_company_profile_id                      (company_profile_id)
#  index_users_on_discarded_at                            (discarded_at)
#  index_users_on_email                                   (email) UNIQUE WHERE ((email)::text <> ''::text)
#  index_users_on_employee_id                             (employee_id) UNIQUE
#  index_users_on_ic_number                               (ic_number)
#  index_users_on_jti                                     (jti) UNIQUE
#  index_users_on_normalized_ic_number_kept_unique        (normalized_ic_number) UNIQUE WHERE ((normalized_ic_number IS NOT NULL) AND (discarded_at IS NULL))
#  index_users_on_reset_password_token                    (reset_password_token) UNIQUE
#  index_users_on_role_id                                 (role_id)
#  index_users_on_username                                (username) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_profile_contact_id => company_profile_contacts.id)
#  fk_rails_...  (company_profile_id => company_profiles.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (role_id => roles.id)
#
