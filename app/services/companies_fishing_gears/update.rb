module CompaniesFishingGears
  class Update
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(gear, attributes, actor: nil)
      ActiveRecord::Base.transaction do
        return Failure(gear) unless gear.update(attributes_for_update(attributes))

        back_to_review = gear.revert_to_pending_for_edit!
        gear.companies_vessel.revert_to_pending_for_edit!
        CompanyProfiles::SyncApprovalStatus.mark_pending!(gear.company_profile)
        if back_to_review && actor&.fisherman?
          Notifications::ProfilingPublisher.call(event: :fishing_gear_review_required, resource: gear)
        end
      end

      Success(gear)
    end

    private

    def attributes_for_update(attributes)
      sanitized = attributes.except(:usage_value)
      return sanitized unless sanitized.key?(:fishing_gear_id)

      sanitized.merge(Snapshots.fishing_gear(sanitized[:fishing_gear_id]))
    end
  end
end
