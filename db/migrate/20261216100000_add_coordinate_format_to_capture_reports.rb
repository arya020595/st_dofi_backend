# How the fisherman entered the coordinates (DD or DMS), so the form can reopen in the same mode.
# latitude/longitude are always decimal degrees.
class AddCoordinateFormatToCaptureReports < ActiveRecord::Migration[8.1]
  def change
    add_column :capture_reports, :coordinate_format, :string, null: false, default: "dd"
  end
end
