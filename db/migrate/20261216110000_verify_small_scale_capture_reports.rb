# Only commercial capture reports need a DoFi Officer's verification; small-scale ones are now verified when they are
# created (CaptureReports::Create). Verify the small-scale reports created before that rule, whether they were pending
# or sent back for amendment, and complete the manifests that were only waiting for them.
class VerifySmallScaleCaptureReports < ActiveRecord::Migration[8.1]
  SMALL_SCALE = "('small_scale_company', 'small_scale_full_time', 'small_scale_part_time')".freeze
  REMARKS = "System reroute: verification is not required for small-scale manifests".freeze

  UNVERIFIED_REPORTS = <<~SQL.squish.freeze
    capture_reports.manifest_id = manifests.id
      AND manifests.fisherman_category IN #{SMALL_SCALE}
      AND capture_reports.capture_report_status <> 'verified'
  SQL

  # Port-In is submitted, so the reports were the last thing open. Run after every report is verified.
  WAITING_MANIFESTS = <<~SQL.squish.freeze
    manifests.fisherman_category IN #{SMALL_SCALE}
      AND manifests.port_in_status = 'submitted'
      AND manifests.manifest_status = 'capture_report_submitted'
      AND EXISTS (SELECT 1 FROM capture_reports WHERE capture_reports.manifest_id = manifests.id)
  SQL

  def up
    safety_assured do
      verify_reports
      clear_amendment_remarks
      record_fishing_gear_usage
      complete_manifests
    end
  end

  # Nothing to restore: the history rows keep the previous states.
  def down; end

  private

  # History is written before the UPDATE, while from_state still holds the current value.
  def verify_reports
    record_history("capture_report_status", "capture_reports.capture_report_status", "verified",
                   "capture_reports, manifests WHERE #{UNVERIFIED_REPORTS}")

    # created_at, not now(): the dashboards place a catch in time by reviewed_at.
    execute <<~SQL.squish
      UPDATE capture_reports
      SET capture_report_status = 'verified', reviewed_at = capture_reports.created_at, reviewed_by_id = NULL,
          capture_report_remarks = NULL, updated_at = now()
      FROM manifests WHERE #{UNVERIFIED_REPORTS}
    SQL
  end

  def clear_amendment_remarks
    execute <<~SQL.squish
      UPDATE manifests SET capture_report_amendment_remarks = NULL, updated_at = now()
      WHERE fisherman_category IN #{SMALL_SCALE} AND capture_report_amendment_remarks IS NOT NULL
    SQL
  end

  # Same sum as Manifests::RecordFishingGearUsage, which every manifest completion must apply once.
  def record_fishing_gear_usage
    execute <<~SQL.squish
      UPDATE companies_fishing_gears
      SET usage_value = COALESCE(companies_fishing_gears.usage_value, 0) + totals.quantity
      FROM (
        SELECT fishing_gear_details.companies_fishing_gear_id AS gear_id, SUM(fishing_gear_details.quantity) AS quantity
        FROM fishing_gear_details
        JOIN capture_reports ON capture_reports.id = fishing_gear_details.capture_report_id
        JOIN manifests ON manifests.id = capture_reports.manifest_id
        WHERE fishing_gear_details.companies_fishing_gear_id IS NOT NULL AND #{WAITING_MANIFESTS}
        GROUP BY fishing_gear_details.companies_fishing_gear_id
      ) AS totals
      WHERE companies_fishing_gears.id = totals.gear_id
    SQL
  end

  def complete_manifests
    record_history("manifest_status", "manifests.manifest_status", "completed",
                   "manifests WHERE #{WAITING_MANIFESTS}")
    execute "UPDATE manifests SET manifest_status = 'completed', updated_at = now() WHERE #{WAITING_MANIFESTS}"
  end

  def record_history(status_type, from_state, to_state, source)
    execute <<~SQL.squish
      INSERT INTO manifest_histories
        (manifest_id, action, status_type, from_state, to_state, remarks, metadata, created_at, updated_at)
      SELECT manifests.id, 'system_reroute', #{quote(status_type)}, #{from_state}, #{quote(to_state)},
             #{quote(REMARKS)}, '{}', now(), now()
      FROM #{source}
    SQL
  end
end
