module FishingGears
  # Creates or updates fishing gears from the master-data CSV (db/data/fishing_gears.csv), run by
  # `bin/rails fishing_gears:import`. Never deletes: gears missing from the CSV are only reported.
  #
  # A row matches a gear by name ignoring case (Parser.key_for), so "drift gill net" updates "Drift Gill Net"; any
  # other difference in the name is a new gear. The stored name is the CSV's spelling. Refused, because the row
  # would not know which gear to update: the same name twice in the CSV, or twice in the DB.
  # All or nothing: any error means nothing is saved.
  class ImportFromCsv
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(path:, dry_run: false)
      rows = Parser.call(path)
      existing = FishingGear.all.group_by { Parser.key_for(it.name) }
      errors = errors_in(rows, existing)
      errors.empty? ? save_all(rows, existing.transform_values(&:first), dry_run) : Failure(errors)
    rescue Parser::InvalidFile, CSV::MalformedCSVError, SystemCallError => e
      Failure([e.message])
    end

    private

    def errors_in(rows, existing)
      rows.flat_map(&:errors) + duplicate_row_errors(rows.select(&:valid?)) + duplicate_gear_errors(existing)
    end

    def duplicate_row_errors(rows)
      rows.group_by(&:key).values.select { it.size > 1 }.map do |same|
        "lines #{same.map(&:line).join(', ')}: #{same.map { it.name.inspect }.join(', ')} are the same gear " \
          "(case is ignored). Keep one row."
      end
    end

    def duplicate_gear_errors(existing)
      existing.values.select { it.size > 1 }.map do |same|
        "the database has #{same.size} gears named #{same.map { it.name.inspect }.join(', ')} (case is ignored), " \
          "so a row can't tell which one to update. Merge them first."
      end
    end

    def save_all(rows, existing, dry_run)
      report, errors = write(rows, existing, dry_run)
      return Failure(errors) if errors.any?

      Success(report.merge(not_in_csv: existing.except(*rows.map(&:key)).values.map(&:name)))
    end

    # One transaction, rolled back on any validation error or on a dry run.
    def write(rows, existing, dry_run)
      report = { created: [], updated: [], unchanged: [] }
      errors = []
      FishingGear.transaction do
        rows.each { |row| errors.concat(save_row(row, existing[row.key] || FishingGear.new, report)) }
        raise ActiveRecord::Rollback if errors.any? || dry_run
      end
      [report, errors]
    end

    # Returns the gear's validation errors, empty when it saved.
    def save_row(row, gear, report)
      gear.assign_attributes(row.attributes)
      record(report, gear)
      return [] if gear.save

      gear.errors.full_messages.map { "line #{row.line} (#{row.name}): #{it}" }
    end

    def record(report, gear)
      if gear.new_record?
        report[:created] << gear.name
      elsif gear.changed?
        report[:updated] << { name: gear.name, changes: gear.changes }
      else
        report[:unchanged] << gear.name
      end
    end
  end
end
