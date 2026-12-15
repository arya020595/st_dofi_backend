class ZoneBlueprint < Blueprinter::Base
  identifier :id

  fields :name, :discarded_at, :created_at, :updated_at

  # Decimal columns serialize as JSON strings ("3.0"); clients expect a number.
  field(:start_range) { |zone| zone.start_range.to_f }
  field(:end_range) { |zone| zone.end_range.to_f }
end
