class AddActiveToCompaniesFishingGears < ActiveRecord::Migration[8.1]
  def change
    add_column :companies_fishing_gears, :active, :boolean, default: true, null: false
  end
end
