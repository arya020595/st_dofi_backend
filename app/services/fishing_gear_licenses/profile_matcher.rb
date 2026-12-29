module FishingGearLicenses
  # Finds the company profile each imported row is about: by rocbn_no, or by owner_ic_no when that is blank. Returns one
  # result per row, Success(profile) or Failure(messages), and locks the profiles for the caller's transaction.
  class ProfileMatcher
    include Dry::Monads[:result]

    def self.call(...) = new(...).call

    def initialize(rows, scope:)
      @rows = rows
      @scope = scope
    end

    def call
      matches = rows.map { find_profile(it) }
      counts = matches.select(&:success?).tally

      matches.map do |match|
        counts.fetch(match, 0) > 1 ? Failure(["The same company profile is in more than one row"]) : match
      end
    end

    private

    attr_reader :rows, :scope

    def find_profile(row)
      rocbn_no = rocbn_no_of(row)
      ic_no = ic_no_of(row)
      return match(by_rocbn_no[rocbn_no], "ROCBN No.") if rocbn_no.present?
      return match(by_owner_ic_no[ic_no], "owner IC No.") if ic_no.present?

      Failure(["A ROCBN No. or an owner IC No. is required"])
    end

    # ROCBN numbers are not unique in the database, so never guess between two profiles.
    def match(found, label)
      return Failure(["No company profile was found with this #{label}"]) if found.blank?
      return Failure(["More than one company profile has this #{label}"]) if found.many?

      Success(found.first)
    end

    # Locked in one fixed order, so two imports at the same time cannot deadlock.
    def profiles
      @profiles ||= CompanyProfiles::ForLicenseRowsQuery.call(
        scope:, rocbn_nos: rows.map { rocbn_no_of(it) }.compact_blank, ic_nos: rows.map { ic_no_of(it) }.compact_blank
      ).order(:id).lock.to_a
    end

    def by_rocbn_no = @by_rocbn_no ||= profiles.group_by(&:rocbn_no)

    def by_owner_ic_no
      @by_owner_ic_no ||= profiles.each_with_object({}) do |profile, found|
        owners = profile.contacts.select { it.kept? && it.designation == "Owner" }
        owners.map { IcNumbers::Normalize.call(it.ic_no) }.uniq.each { |ic_no| (found[ic_no] ||= []) << profile }
      end
    end

    # A sheet cell may arrive as a number.
    def rocbn_no_of(row) = row[:rocbn_no].to_s.strip
    def ic_no_of(row) = IcNumbers::Normalize.call(row[:owner_ic_no])
  end
end
