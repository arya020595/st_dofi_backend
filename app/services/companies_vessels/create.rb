module CompaniesVessels
  class Create
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(company_profile, attributes, actor: nil)
      vessel = company_profile.companies_vessels.new(attributes)

      ActiveRecord::Base.transaction do
        return Failure(vessel) unless vessel.save

        CompanyProfiles::SyncWorkerQuota.call(company_profile)
        CompanyProfiles::SyncApprovalStatus.mark_pending!(company_profile)
        Notifications::ProfilingPublisher.call(event: :vessel_review_required, resource: vessel) if actor&.fisherman?
      end

      Success(vessel)
    end
  end
end
