# VMS (Vessel Monitoring System) Yes/No answer on Request Port-Out, next to ais_tracking.
class AddVmsTrackingToManifests < ActiveRecord::Migration[8.1]
  def change
    add_column :manifests, :vms_tracking, :boolean, null: false, default: false
  end
end
