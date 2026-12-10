module Manifests
  class SetCrew
    def self.call(...) = new.call(...)

    # Replace-all-on-save: the crew list is resubmitted as a whole document with the manifest
    # (Flow 1), not managed as independently created/destroyed rows.
    #
    # - registered_crew / crew_ids: approved companies_crews. registered_crew entries also carry the per-trip
    #   employment_type, passport_number and passport_expiry_date; crew_ids are the same without any of them.
    # - ad_hoc_crew: free-typed rows carrying all their own details.
    def call(manifest, crew_ids: [], ad_hoc_crew: [], registered_crew: [])
      registered = Array(crew_ids).map { |id| { companies_crew_id: id } } + Array(registered_crew)
      replace_crew(manifest, registered, ad_hoc_crew)
      manifest
    rescue ActiveRecord::RecordInvalid => e
      raise unless e.record.is_a?(CrewManifest)

      surface_crew_errors(manifest, e.record)
    end

    private

    def replace_crew(manifest, registered, ad_hoc_crew)
      manifest.crew_manifests.destroy_all
      registered.each { |entry| snapshot_from_companies_crew(manifest, entry) }
      Array(ad_hoc_crew).each { |attributes| manifest.crew_manifests.create!(attributes) }
    end

    # Callers rescue RecordInvalid into Failure(manifest) and render manifest.errors, so a bad crew row's
    # messages (e.g. "PVV needs a passport expiry date") must end up on the manifest or the client gets none.
    def surface_crew_errors(manifest, crew_manifest)
      label = crew_manifest.crew_name.presence || "Crew member"
      crew_manifest.errors.full_messages.each { |message| manifest.errors.add(:base, "#{label}: #{message}") }
      raise ActiveRecord::RecordInvalid, manifest
    end

    # Identity data always comes from the approved master record; only the per-trip fields may come from the entry.
    def snapshot_from_companies_crew(manifest, entry)
      entry = entry.to_h.with_indifferent_access
      crew = CompaniesCrew.kept.approved.find(entry[:companies_crew_id])
      overrides = entry.slice(:employment_type, :passport_number, :passport_expiry_date).compact_blank
      manifest.crew_manifests.create!(master_snapshot(crew).merge(overrides))
    end

    def master_snapshot(crew)
      { companies_crew: crew, crew_name: crew.crew_name, ic_number: crew.ic_number,
        passport_number: crew.passport_number, date_of_birth: crew.date_of_birth,
        position: crew.position&.name, nationality: crew.nationality }
    end
  end
end
