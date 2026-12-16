module CompaniesDocuments
  class Update
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    # Validates size/content-type before attaching, not after: `file` is `has_one_attached` on an
    # already-persisted document, so `.attach` replaces the previous file immediately regardless of
    # what a subsequent validation says — an invalid re-upload must never destroy a document that
    # was already approved.
    def call(document, file, actor: nil)
      return reject(document, "must be smaller than 10 MB") if file.size > CompaniesDocument::MAX_FILE_SIZE

      attach_valid_pdf(document, file, actor)
    rescue ActiveStorage::IntegrityError, Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
      document.errors.add(:file, "could not be uploaded: #{e.message}")
      Failure(document)
    end

    private

    def attach_valid_pdf(document, file, actor)
      blob = Attachments::UploadFromParam.call(file)
      unless CompaniesDocument::ALLOWED_CONTENT_TYPES.include?(blob.content_type)
        blob.purge
        return reject(document, "must be a PDF")
      end

      document.file.attach(blob)
      persist(document, actor)
    end

    def persist(document, actor)
      ActiveRecord::Base.transaction do
        return Failure(document) unless document.save

        back_to_review = document.revert_to_pending_for_edit!
        CompanyProfiles::SyncApprovalStatus.mark_pending!(document.company_profile)
        if back_to_review && actor&.fisherman?
          Notifications::ProfilingPublisher.call(event: :document_review_required, resource: document)
        end
      end

      Success(document)
    end

    def reject(document, message)
      document.errors.add(:file, message)
      Failure(document)
    end
  end
end
