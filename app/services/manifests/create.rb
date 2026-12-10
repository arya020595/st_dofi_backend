module Manifests
  class Create
    include Dry::Monads[:result]

    # Denormalized onto the manifest (drives the dual-path AASM guards) from the company_profile's
    # own registration_type — never client-submitted, same reasoning as company_profile itself
    # (see Users::RegisterFisherman). An unrecognized registration_type maps to nil, which
    # Manifest's own `validates :fisherman_category, presence: true` already catches cleanly.
    FISHERMAN_CATEGORY_BY_REGISTRATION_TYPE = {
      "Commercial" => "commercial",
      "Small-Scale (Company)" => "small_scale_company",
      "Small - Scale (Full-Time)" => "small_scale_full_time",
      "Small - Scale (Part-Time)" => "small_scale_part_time"
    }.freeze

    def self.call(...) = new.call(...)

    # company_profile is server-derived from the acting fisherman, never client-submitted — see
    # Users::RegisterFisherman for the precedent of not trusting client input for identity/ownership.
    def call(attributes, company_profile:, actor:)
      manifest = build_manifest(attributes, company_profile, actor)
      return Failure(manifest) unless vessel_valid?(manifest) && captain_valid?(manifest, attributes[:captain_crew_id])

      ActiveRecord::Base.transaction { persist!(manifest, attributes, company_profile) }
      Success(manifest)
    rescue ActiveRecord::RecordInvalid
      Failure(manifest)
    end

    private

    def persist!(manifest, attributes, company_profile)
      manifest.save!
      set_support_vessels!(manifest, attributes, company_profile)
      SetCrew.call(manifest, crew_ids: attributes[:crew_ids], ad_hoc_crew: attributes[:ad_hoc_crew],
                             registered_crew: attributes[:registered_crew])
    end

    def build_manifest(attributes, company_profile, actor)
      Manifest.new(sanitized_attributes(attributes).merge(
                     manifest_number: next_manifest_number, created_by: actor, company_profile: company_profile,
                     company_name: company_profile.company_name,
                     fisherman_category: FISHERMAN_CATEGORY_BY_REGISTRATION_TYPE[company_profile.registration_type],
                     **snapshots(attributes, company_profile)
                   ))
    end

    def snapshots(attributes, company_profile)
      vessel = company_profile.companies_vessels.kept.find_by(id: attributes[:companies_vessel_id])
      captain = find_captain(company_profile, attributes[:captain_crew_id])
      Snapshots.vessel(vessel).merge(Snapshots.captain(captain))
               .merge(port_snapshot(attributes))
               .merge(zone_snapshot(attributes))
    end

    def port_snapshot(attributes)
      { port_out_name: Snapshots.port_name(attributes[:port_out_id]),
        port_in_name: Snapshots.port_name(attributes[:port_in_id]) }
    end

    def zone_snapshot(attributes)
      { zone_name: Snapshots.zone_name(attributes[:zone_id]) }
    end

    def sanitized_attributes(attributes)
      attributes.except(:crew_ids, :ad_hoc_crew, :registered_crew, :companies_vessel_id, :captain_crew_id,
                        :support_vessel_id, :support_vessel_ids, :has_support_vessel, :fisherman_category)
    end

    def find_captain(company_profile, captain_crew_id)
      return nil if captain_crew_id.blank?

      company_profile.companies_crews.kept.find_by(id: captain_crew_id)
    end

    def set_support_vessels!(manifest, attributes, company_profile)
      support_vessel_ids = attributes[:support_vessel_ids] || Array(attributes[:support_vessel_id])
      has_support_vessel = support_vessel_requested?(attributes, support_vessel_ids)
      result = SetSupportVessels.call(manifest, support_vessel_ids: support_vessel_ids,
                                                has_support_vessel: has_support_vessel,
                                                company_profile: company_profile)
      raise ActiveRecord::RecordInvalid, manifest if result.failure?
    end

    def support_vessel_requested?(attributes, support_vessel_ids)
      return attributes[:has_support_vessel] if attributes.key?(:has_support_vessel)

      support_vessel_ids.any?
    end

    def vessel_valid?(manifest)
      return true if manifest.companies_vessel&.approved?

      manifest.errors.add(:companies_vessel_id, "must reference an approved vessel owned by this company")
      false
    end

    # Checked against the originally requested id, not manifest.captain_crew_id — find_captain scopes
    # the lookup to this company, so a captain_crew_id for someone else's crew resolves to a nil
    # association, which would otherwise be indistinguishable from "no captain requested at all".
    def captain_valid?(manifest, requested_captain_crew_id)
      return true if requested_captain_crew_id.blank? || boat_captain?(manifest.captain_crew)

      manifest.errors.add(:captain_crew_id, "must reference an approved Boat Captain owned by this company")
      false
    end

    def boat_captain?(crew)
      crew&.approved? && crew.position&.name == "Boat Captain"
    end

    def next_manifest_number
      SequenceGenerator.next_value(key: :manifest_number, prefix: "DOF-#{Date.current.strftime('%Y%m%d')}-")
    end
  end
end
