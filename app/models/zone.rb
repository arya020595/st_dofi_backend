class Zone < ApplicationRecord
  include Discard::Model

  validates :name, presence: true
  validates :start_range, presence: true
  validates :end_range, presence: true
  validates :start_range, numericality: true
  validates :end_range, numericality: true

  def self.ransackable_attributes(_auth_object = nil)
    %w[id name start_range end_range discarded_at created_at updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end
end

# == Schema Information
#
# Table name: zones
# Database name: primary
#
#  id           :uuid             not null, primary key
#  discarded_at :datetime
#  end_range    :decimal(8, 2)
#  name         :string           not null
#  start_range  :decimal(8, 2)
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#
# Indexes
#
#  index_zones_on_discarded_at  (discarded_at)
#
