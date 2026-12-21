module CompaniesCrews
  class Create
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(company_profile, attributes, actor: nil)
      crew = company_profile.companies_crews.new(attributes)

      ActiveRecord::Base.transaction do
        return Failure(crew) unless crew.save

        CompanyProfiles::SyncApprovalStatus.mark_pending!(company_profile)
        Notifications::ProfilingPublisher.call(event: :crew_review_required, resource: crew) if actor&.fisherman?
      end

      Success(crew)
    end
  end
end
