def fishing_gear_import_value(value)
  value.is_a?(BigDecimal) ? value.to_s("F") : value.inspect
end

def fishing_gear_import_changes(changes)
  changes.map { |field, (from, to)| "#{field} #{fishing_gear_import_value(from)} -> #{fishing_gear_import_value(to)}" }
         .join(", ")
end

def puts_fishing_gear_import_list(label, names)
  puts "#{label} (#{names.size}): #{names.join(', ')}"
end

def print_fishing_gear_import_report(report)
  puts_fishing_gear_import_list("Created", report[:created])
  puts "Updated (#{report[:updated].size}):"
  report[:updated].each { puts "  #{it[:name]}: #{fishing_gear_import_changes(it[:changes])}" }
  puts_fishing_gear_import_list("Unchanged", report[:unchanged])
  puts_fishing_gear_import_list("Not in the CSV, left as they are", report[:not_in_csv])
end

namespace :fishing_gears do
  desc "Create or update fishing gears from db/data/fishing_gears.csv. A row matches a gear by name ignoring case; " \
       "any other name is a new gear. Nothing is ever deleted. " \
       "FILE=path for another CSV, DRY_RUN=1 to preview without saving."
  task import: :environment do
    path = ENV.fetch("FILE", Rails.root.join("db/data/fishing_gears.csv").to_s)
    dry_run = ActiveModel::Type::Boolean.new.cast(ENV.fetch("DRY_RUN", nil))

    result = FishingGears::ImportFromCsv.call(path:, dry_run:)
    if result.failure?
      abort ["Fishing gear import refused, nothing was saved (#{path}):", *result.failure.map { "  - #{it}" },
             "Fix it and run again."].join("\n")
    end

    puts "Fishing gear import from #{path}#{' (DRY RUN, nothing saved)' if dry_run}"
    print_fishing_gear_import_report(result.value!)
  end
end
