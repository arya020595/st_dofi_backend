# One row per fishing gear license a company has registered. company_profiles keeps the newest one, so every profile
# that already has a license starts its history with it.
class CreateFishingGearLicenses < ActiveRecord::Migration[8.1]
  def up
    create_table :fishing_gear_licenses, id: :uuid do |t|
      t.references :company_profile, type: :uuid, null: false, foreign_key: true
      t.string :license_no, null: false
      t.date :issue_date, null: false
      t.date :expiry_date, null: false
      t.timestamps
    end

    safety_assured { backfill }
  end

  def down
    drop_table :fishing_gear_licenses
  end

  private

  def backfill
    execute <<~SQL.squish
      INSERT INTO fishing_gear_licenses
        (company_profile_id, license_no, issue_date, expiry_date, created_at, updated_at)
      SELECT id, fisherman_card_no, issue_date, license_expiry_date, now(), now()
      FROM company_profiles
      WHERE fisherman_card_no <> '' AND issue_date IS NOT NULL AND license_expiry_date IS NOT NULL
    SQL
  end
end
