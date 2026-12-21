module Manifests
  # A crew member, captain or vessel on a trip that has not ported in yet can't go out on another one.
  # Call it inside the transaction that moves the manifest towards the sea, before firing the event.
  class CheckAvailability
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    # The company lock matters: two port-outs sharing crew are different manifests, so their own locks don't stop them
    # from passing this check at the same moment. Crew and vessels always belong to the manifest's company.
    def call(manifest)
      manifest.company_profile.lock!
      messages = [still_at_sea("Crew still at sea until their vessel ports in", crew_at_sea(manifest)),
                  still_at_sea("Vessels still at sea until they port in", vessels_at_sea(manifest))].compact
      return Success(manifest) if messages.empty?

      messages.each { |message| manifest.errors.add(:base, message) }
      Failure(manifest)
    end

    private

    def still_at_sea(message, names)
      "#{message}: #{names.join(', ')}" if names.any?
    end

    def crew_at_sea(manifest)
      ids = [manifest.captain_crew_id, *manifest.crew_manifests.pluck(:companies_crew_id)]
      CrewAtSeaQuery.call(scope: CompaniesCrew.where(id: ids.compact)).order(:crew_name).pluck(:crew_name)
    end

    def vessels_at_sea(manifest)
      ids = [manifest.companies_vessel_id, *manifest.manifest_support_vessels.pluck(:companies_vessel_id)]
      VesselsAtSeaQuery.call(scope: CompaniesVessel.where(id: ids)).order(:vessel_name).pluck(:vessel_name)
    end
  end
end
