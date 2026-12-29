module FishingGearLicenses
  # Renews the licenses in an imported sheet. All or nothing: any error means nothing is saved, and every row's errors
  # are returned together. Rows equal to the profile's newest license are skipped, so a full export can be sent back
  # with only some rows changed, and sending the same sheet twice is harmless. A dry run only checks.
  class BulkRenew
    include Dry::Monads[:result]

    MAX_ROWS = 1000

    def self.call(...) = new.call(...)

    def call(rows, scope:, dry_run: false)
      return too_many_rows if rows.size > MAX_ROWS

      report = { renewed: 0, skipped: 0 }
      errors = []
      ActiveRecord::Base.transaction do
        renew_all(rows, scope, report, errors)
        raise ActiveRecord::Rollback if errors.any? || dry_run
      end
      errors.empty? ? Success(report) : Failure(errors:)
    end

    private

    def too_many_rows = Failure(errors: [error(nil, nil, ["At most #{MAX_ROWS} rows can be imported at once"])])

    def renew_all(rows, scope, report, errors)
      numbers = rows.pluck(:profile_number)
      profiles = locked_profiles(scope, numbers)
      repeated = numbers.tally.select { |_number, count| count > 1 }

      rows.each_with_index do |row, index|
        number = row[:profile_number]
        messages = repeated.key?(number) ? ["Profile number is repeated"] : renew(profiles[number], row, report)
        errors << error(index, number, messages) if messages.any?
      end
    end

    # Locked in one fixed order, so two imports at the same time cannot deadlock.
    def locked_profiles(scope, numbers)
      scope.where(profile_number: numbers).order(:id).lock.index_by(&:profile_number)
    end

    # Returns the row's error messages, empty when it was renewed or skipped.
    def renew(profile, row, report)
      return ["Profile number was not found"] if profile.nil?

      if unchanged?(profile, row)
        report[:skipped] += 1
        return []
      end

      result = Renew.call(profile, row)
      return result.failure.errors.full_messages if result.failure?

      report[:renewed] += 1
      []
    end

    def unchanged?(profile, row)
      profile.fishing_gear_license_details = row
      !profile.changed?
    ensure
      profile.restore_attributes
    end

    def error(index, profile_number, messages) = { index:, profile_number:, messages: }
  end
end
