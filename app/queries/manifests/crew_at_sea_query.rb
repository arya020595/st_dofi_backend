module Manifests
  # Narrows a CompaniesCrew relation to the people on a trip that has not ported in yet. The captain is matched on their
  # own because a manifest may name one who is missing from its crew list.
  class CrewAtSeaQuery
    def self.call(scope:)
      trips = Manifest.currently_out
      crew_lists = CrewManifest.where(manifest_id: trips.select(:id))

      scope.where(id: crew_lists.select(:companies_crew_id)).or(scope.where(id: trips.select(:captain_crew_id)))
    end
  end
end
