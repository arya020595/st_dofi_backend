# A record that fills one of a company profile's required profiling tabs (Boat, Fishing Gear, Fisherman/Crew, Uploaded
# Documents). Creating, discarding or restoring one can change whether the profile is complete, and these records are
# created and discarded from many places across both audiences, so the profile is refreshed from callbacks rather than
# from each call site (docs/architecture/thin-controllers-and-query-objects.md §5).
module ProfilingTab
  extend ActiveSupport::Concern

  included do
    after_create :refresh_company_profile_completeness
    after_discard :refresh_company_profile_completeness
    after_undiscard :refresh_company_profile_completeness
  end

  private

  def refresh_company_profile_completeness
    CompanyProfiles::SyncApprovalStatus.refresh_completeness!(company_profile)
  end
end
