module CaptureReports
  class Create
    include Dry::Monads[:result]

    NO_VERIFICATION_REMARKS = "Verification is not required for small-scale manifests".freeze

    def self.call(...) = new.call(...)

    def call(manifest, attributes, actor: nil)
      attributes = Photos.upload(attributes)
      manifest.with_lock do
        result = create_report(manifest, attributes, actor)
        if result.success? && manifest.capture_report_submitted?
          Notifications::ManifestPublisher.enqueue(event: :capture_report_review_required, manifest:,
                                                   capture_report: result.value!)
        end
        result
      end
    end

    private

    def create_report(manifest, attributes, actor)
      report = manifest.capture_reports.new(attributes)
      if manifest.completed?
        report.errors.add(:base, "Capture reports cannot be added to a completed manifest")
        return Failure(report)
      end
      return Failure(report) unless report.save

      verify_without_review(report) if manifest.small_scale?
      manifest.complete_capture_report!(actor: actor) if manifest.awaiting_port_in_approval?
      Success(report)
    end

    # Only commercial reports go to a DoFi Officer. No actor or reviewer is recorded because nobody reviewed it;
    # reviewed_at is still stamped because the dashboards place a verified catch in time by it.
    def verify_without_review(report)
      report.verify!(remarks: NO_VERIFICATION_REMARKS)
      report.update!(reviewed_at: Time.current)
    end
  end
end
