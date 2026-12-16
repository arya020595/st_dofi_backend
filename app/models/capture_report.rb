class CaptureReport < ApplicationRecord
  include AASM
  include HasManifestHistory

  ALLOWED_PHOTO_TYPES = %w[image/jpeg image/png image/webp].freeze
  MAX_PHOTO_SIZE = 5.megabytes
  COORDINATE_FORMATS = %w[dd dms].freeze

  belongs_to :manifest
  belongs_to :zone, optional: true
  belongs_to :reviewed_by, class_name: "User", optional: true

  has_many :fish_capture_details, dependent: :destroy
  has_many :fishing_gear_details, dependent: :destroy

  # Photo of the catch (camera or gallery), sent with the report's own create/update.
  has_one_attached :photo

  before_validation :assign_number_without_database_trigger, on: :create
  validate :manifest_not_skipped, on: :create
  validate :photo_type_and_size, if: -> { photo.attached? }

  # Decimal degrees only. Without this, a DMS string ("4° 56' 43.8\" N") is silently cast to its degrees (4.0).
  # Checked only when just submitted, so an older out-of-range report can still be reviewed.
  validates :latitude, numericality: { in: -90..90 }, allow_nil: true, if: :latitude_came_from_user?
  validates :longitude, numericality: { in: -180..180 }, allow_nil: true, if: :longitude_came_from_user?

  # Only which input mode the form reopens in; latitude/longitude are decimal degrees either way.
  validates :coordinate_format, inclusion: { in: COORDINATE_FORMATS }

  # preload, not with_attached_photo: that one uses `includes`, which turns into a JOIN as soon as a policy scope
  # joins manifests, and the join through variant records fails against the uuid record_id column.
  scope :with_photo, -> { preload(photo_attachment: :blob) }
  scope :unverified, -> { where.not(capture_report_status: "verified") }

  def self.ransackable_attributes(_auth_object = nil)
    %w[id capture_report_number manifest_id zone_id zone_area capture_report_status capture_report_remarks
       reviewed_by_id reviewed_at created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def self.capture_report_number_trigger_available?
    return @capture_report_number_trigger_available if defined?(@capture_report_number_trigger_available)

    @capture_report_number_trigger_available = connection.select_value(<<~SQL.squish)
      SELECT to_regclass('public.capture_report_number_sequence') IS NOT NULL
    SQL
  end

  def manifest_id_for_history = manifest_id

  # Commercial: final once a DoFi Officer verified it. Small-scale is verified from the start (CaptureReports::Create),
  # so it is final once the manifest completes.
  def editable? = manifest.small_scale? ? !manifest.completed? : !verified?

  # Only the transition table lives here; the services in app/services/capture_reports fire the events, stamp the
  # review and let the manifest move on.
  aasm column: :capture_report_status, whiny_persistence: true do
    state :pending_verification, initial: true
    state :verified
    state :needs_amendment

    event(:verify)            { transitions from: :pending_verification, to: :verified }
    event(:request_amendment) { transitions from: :pending_verification, to: :needs_amendment }
    event(:resubmit)          { transitions from: :needs_amendment, to: :pending_verification }

    after_all_transitions :record_catch_history
  end

  private

  def photo_type_and_size
    errors.add(:photo, "must be a JPEG, PNG, or WebP image") unless ALLOWED_PHOTO_TYPES.include?(photo.content_type)
    errors.add(:photo, "must be smaller than 5 MB") if photo.byte_size > MAX_PHOTO_SIZE
  end

  def manifest_not_skipped
    errors.add(:base, "Capture report was skipped for this manifest") if manifest&.capture_report_skipped?
  end

  # PostgreSQL functions and triggers are not represented by db/schema.rb. The normal application
  # path uses the BEFORE INSERT trigger from the migration; this fallback keeps schema-loaded test
  # databases functional until they are rebuilt from a SQL structure dump.
  def assign_number_without_database_trigger
    return if capture_report_number.present? || self.class.capture_report_number_trigger_available?

    self.capture_report_number = CaptureReports::NumberGenerator.call
  end

  def record_catch_history(actor: nil, remarks: nil, **)
    record_history!("capture_report_status", actor: actor, remarks: remarks)
  end
end

# == Schema Information
#
# Table name: capture_reports
# Database name: primary
#
#  id                     :uuid             not null, primary key
#  capture_report_number  :string           not null
#  capture_report_remarks :text
#  capture_report_status  :string           default("pending_verification"), not null
#  coordinate_format      :string           default("dd"), not null
#  latitude               :decimal(10, 8)
#  longitude              :decimal(11, 8)
#  reviewed_at            :datetime
#  zone_area              :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  manifest_id            :uuid             not null
#  reviewed_by_id         :uuid
#  zone_id                :uuid
#
# Indexes
#
#  index_capture_reports_on_capture_report_status  (capture_report_status)
#  index_capture_reports_on_manifest_id            (manifest_id)
#  index_capture_reports_on_number                 (capture_report_number) UNIQUE
#  index_capture_reports_on_reviewed_by_id         (reviewed_by_id)
#  index_capture_reports_on_zone_id                (zone_id)
#
# Foreign Keys
#
#  fk_rails_...  (manifest_id => manifests.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#  fk_rails_...  (zone_id => zones.id)
#
