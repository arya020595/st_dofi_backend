module CompaniesCrews
  class Update
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(crew, attributes, actor: nil)
      ActiveRecord::Base.transaction do
        return Failure(crew) unless crew.update(attributes)

        back_to_review = crew.revert_to_pending_for_edit!
        CompanyProfiles::SyncApprovalStatus.mark_pending!(crew.company_profile)
        if back_to_review && actor&.fisherman?
          Notifications::ProfilingPublisher.call(event: :crew_review_required, resource: crew)
        end
      end

      Success(crew)
    end
  end
end
