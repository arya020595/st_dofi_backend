class AddEngagementDetailsToCrews < ActiveRecord::Migration[8.1]
  def change
    safety_assured do
      change_table :companies_crews, bulk: true do |t|
        t.string :employment_type, default: "employment", null: false
        t.date :visa_expiry_date
      end
    end
    add_column :crew_manifests, :visa_expiry_date, :date
  end
end
