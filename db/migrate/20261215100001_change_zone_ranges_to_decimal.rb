# Zone ranges are nautical miles and may be fractional (e.g. 2.5).
class ChangeZoneRangesToDecimal < ActiveRecord::Migration[8.1]
  # strong_migrations flags the type change because it rewrites the table; zones is a small reference table.
  def up
    safety_assured do
      change_table :zones, bulk: true do |t|
        t.change :start_range, :decimal, precision: 8, scale: 2
        t.change :end_range, :decimal, precision: 8, scale: 2
      end
    end
  end

  # Rounds any fractional range back to a whole number.
  def down
    safety_assured do
      change_table :zones, bulk: true do |t|
        t.change :start_range, :integer
        t.change :end_range, :integer
      end
    end
  end
end
