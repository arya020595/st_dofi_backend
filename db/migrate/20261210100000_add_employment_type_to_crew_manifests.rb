# Existing crew manifest rows default to employment.
class AddEmploymentTypeToCrewManifests < ActiveRecord::Migration[8.1]
  def change
    add_column :crew_manifests, :employment_type, :string, null: false, default: "employment"
  end
end
