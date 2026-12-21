module CompaniesVessels
  class Update
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(vessel, attributes, actor: nil)
      ActiveRecord::Base.transaction do
        return Failure(vessel) unless vessel.update(attributes)

        back_to_review = vessel.revert_to_pending_for_edit!
        CompanyProfiles::SyncWorkerQuota.call(vessel.company_profile)
        CompanyProfiles::SyncApprovalStatus.mark_pending!(vessel.company_profile)
        if back_to_review && actor&.fisherman?
          Notifications::ProfilingPublisher.call(event: :vessel_review_required, resource: vessel)
        end
      end

      Success(vessel)
    end
  end
end
