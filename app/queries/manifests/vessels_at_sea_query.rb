module Manifests
  # Narrows a CompaniesVessel relation to the vessels on a trip that has not ported in yet, as main or support vessel.
  class VesselsAtSeaQuery
    def self.call(scope:)
      trips = Manifest.currently_out
      support = ManifestSupportVessel.where(manifest_id: trips.select(:id))

      scope.where(id: trips.select(:companies_vessel_id)).or(scope.where(id: support.select(:companies_vessel_id)))
    end
  end
end
