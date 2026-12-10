class CrewManifest < ApplicationRecord
  # "employment": identified by IC number. "pvv": Professional Visit Visa, identified by passport number + expiry.
  EMPLOYMENT_TYPES = %w[employment pvv].freeze

  belongs_to :manifest
  belongs_to :companies_crew, optional: true

  validates :crew_name, presence: true
  validates :employment_type, inclusion: { in: EMPLOYMENT_TYPES }

  with_options if: :employment? do
    validates :ic_number, presence: true
  end

  with_options if: :pvv? do
    validates :passport_number, :passport_expiry_date, presence: true
    validates :passport_expiry_date, comparison: { greater_than: -> { Date.current } }, allow_nil: true
  end

  def employment? = employment_type == "employment"
  def pvv? = employment_type == "pvv"

  def self.ransackable_attributes(_auth_object = nil)
    %w[id manifest_id companies_crew_id crew_name ic_number passport_number passport_expiry_date employment_type
       position nationality date_of_birth created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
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
