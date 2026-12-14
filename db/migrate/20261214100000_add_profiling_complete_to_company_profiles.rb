class AddProfilingCompleteToCompanyProfiles < ActiveRecord::Migration[8.1]
  def up
    add_column :company_profiles, :profiling_complete, :boolean, null: false, default: false
    backfill_profiling_complete
  end

  def down
    remove_column :company_profiles, :profiling_complete
  end

  private

  # A profile is complete once each required profiling tab (Boat, Fishing Gear, Fisherman/Crew, Uploaded Documents)
  # holds at least one kept record. A gear only counts while its vessel is kept: the gear tab lives under a vessel.
  # approval_status is deliberately left alone: a profile approved before this rule existed keeps its approval (the
  # fisherman app locks Request Port-Out while the profile is pending) until its next re-review.
  def backfill_profiling_complete
    safety_assured do
      execute <<~SQL.squish
        UPDATE company_profiles
        SET profiling_complete = (
          EXISTS (SELECT 1 FROM companies_vessels v
                  WHERE v.company_profile_id = company_profiles.id AND v.discarded_at IS NULL)
          AND EXISTS (SELECT 1 FROM companies_fishing_gears g
                      INNER JOIN companies_vessels gv ON gv.id = g.companies_vessel_id
                      WHERE g.company_profile_id = company_profiles.id
                        AND g.discarded_at IS NULL AND gv.discarded_at IS NULL)
          AND EXISTS (SELECT 1 FROM companies_crews c
                      WHERE c.company_profile_id = company_profiles.id AND c.discarded_at IS NULL)
          AND EXISTS (SELECT 1 FROM companies_documents d
                      WHERE d.company_profile_id = company_profiles.id AND d.discarded_at IS NULL)
        )
      SQL
    end
  end
end
