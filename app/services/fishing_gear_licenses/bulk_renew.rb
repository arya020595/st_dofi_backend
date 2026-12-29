module FishingGearLicenses
  # Renews the licenses in an imported sheet. Rows that can be renewed are saved; the others are returned as they were
  # sent, with their errors, so only those need fixing and importing again. Rows equal to the profile's newest license
  # are skipped, so importing the same sheet twice is harmless.
  # With check_only the report is the same, but nothing is saved.
  class BulkRenew
    include Dry::Monads[:result]

    MAX_ROWS = 1000
    ROW_KEYS = %i[rocbn_no owner_ic_no license_no issue_date expiry_date].freeze

    def self.call(...) = new.call(...)

    def call(rows, scope:, check_only: false)
      return Failure(errors: ["At most #{MAX_ROWS} rows can be imported at once"]) if rows.size > MAX_ROWS

      results = []
      ActiveRecord::Base.transaction do
        results = renew_all(rows, scope)
        raise ActiveRecord::Rollback if check_only
      end
      Success(report(rows, results))
    end

    private

    # One result per row: Success(:renewed), Success(:skipped) or Failure(messages).
    def renew_all(rows, scope)
      rows.zip(ProfileMatcher.call(rows, scope:)).map do |row, match|
        match.success? ? renew(match.value!, row) : match
      end
    end

    def renew(profile, row)
      return Success(:skipped) if unchanged?(profile, row)

      result = Renew.call(profile, row)
      result.success? ? Success(:renewed) : Failure(result.failure.errors.full_messages)
    end

    def unchanged?(profile, row)
      profile.fishing_gear_license_details = row
      !profile.changed?
    ensure
      profile.restore_attributes
    end

    def report(rows, results)
      failed_rows = rows.zip(results).each_with_index.filter_map do |(row, result), row_index|
        { row_index:, **ROW_KEYS.index_with { row[it] }, errors: result.failure } if result.failure?
      end

      { renewed_count: results.count(Success(:renewed)), skipped_count: results.count(Success(:skipped)),
        failed_count: failed_rows.size, failed_rows: }
    end
  end
end
