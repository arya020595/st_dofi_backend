# The fisherman's own note on where they are heading. Not port_out_amendment_remarks, which is the reviewer's.
class AddPortOutRemarksToManifests < ActiveRecord::Migration[8.1]
  def change
    add_column :manifests, :port_out_remarks, :text
  end
end
