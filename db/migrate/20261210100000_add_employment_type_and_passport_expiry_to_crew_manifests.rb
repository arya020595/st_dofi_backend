# A crew member on a manifest is either on a normal employment (identified by IC number) or on a
# Professional Visit Visa, "pvv" (identified by passport number + passport expiry date). The type decides which
# identity fields are required (see CrewManifest). passport_number already exists on this table.
#
# Every existing row passes today's rules, so the default backfills them all as "employment".
class AddEmploymentTypeAndPassportExpiryToCrewManifests < ActiveRecord::Migration[8.1]
  def change
    safety_assured do
      change_table :crew_manifests, bulk: true do |t|
        t.string :employment_type, null: false, default: "employment" # employment, pvv
        t.date :passport_expiry_date
      end
    end
  end
end
