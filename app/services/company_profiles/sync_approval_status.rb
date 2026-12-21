module CompanyProfiles
  # Owns a company profile's approval state: approval_status (pending/approved) and profiling_complete. Keeping both
  # columns behind this one class enforces the rule that a profile is only approved once every profiling tab is
  # filled (profiles approved before that rule are grandfathered, see refresh_completeness!).
  class SyncApprovalStatus
    APPROVABLE_ASSOCIATIONS = %i[
      companies_vessels
      companies_fishing_gears
      companies_crews
      companies_documents
    ].freeze

    PENDING_ATTRIBUTES = { approval_status: "pending", approved_at: nil, approved_by: nil, date_approval: nil }.freeze

    def self.mark_pending!(company_profile)
      new(company_profile).mark_pending!
    end

    def self.refresh_after_review!(company_profile, actor:)
      new(company_profile).refresh_after_review!(actor: actor)
    end

    # Called by ProfilingTab whenever a tab record is created, discarded or restored.
    def self.refresh_completeness!(company_profile)
      new(company_profile).refresh_completeness!
    end

    def initialize(company_profile)
      @company_profile = company_profile
    end

    def mark_pending!
      company_profile.update!(PENDING_ATTRIBUTES)
    end

    def refresh_after_review!(actor:)
      return mark_pending! unless company_profile.profiling_complete? && approvables.all?(&:approved?)

      company_profile.update!(
        approval_status: "approved",
        approved_at: Time.current,
        approved_by: actor.id,
        date_approval: Date.current
      )
    end

    # Approval is withdrawn only when a complete profile loses a tab. A profile approved before the completeness rule
    # existed, while a tab was still empty, keeps its approval until its next re-review, since the fisherman app locks
    # Request Port-Out while the profile is pending.
    #
    # update_columns deliberately skips the profile's own validations (like User::EntityUserCounting): this runs from
    # a tab record's create/discard callback, and an unrelated data issue on the profile must never block that.
    def refresh_completeness!
      complete = profiling_tabs_filled?
      attributes = { profiling_complete: complete }
      attributes.merge!(PENDING_ATTRIBUTES) if company_profile.profiling_complete? && !complete
      company_profile.update_columns(attributes) # rubocop:disable Rails/SkipsModelValidations
    end

    private

    attr_reader :company_profile

    def approvables
      @approvables ||= APPROVABLE_ASSOCIATIONS.flat_map do |association_name|
        company_profile.public_send(association_name).kept.to_a
      end
    end

    # The approvable associations are also the required profiling tabs (Boat, Fishing Gear, Fisherman/Crew, Uploaded
    # Documents); each must hold at least one kept record.
    def profiling_tabs_filled?
      APPROVABLE_ASSOCIATIONS.all? { |association_name| tab_records(association_name).exists? }
    end

    # A gear only counts while its vessel is kept, since the Fishing Gear tab lists gears under their vessel.
    def tab_records(association_name)
      records = company_profile.public_send(association_name).kept
      return records unless association_name == :companies_fishing_gears

      records.joins(:companies_vessel).merge(CompaniesVessel.kept)
    end
  end
end
