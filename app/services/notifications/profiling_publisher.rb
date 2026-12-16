module Notifications
  class ProfilingPublisher
    # event => [recipients, title, resource label, message]. Recipients are either :fishermen or the Notify permission
    # that subscribes an officer role.
    EVENTS = {
      vessel_review_required: [
        "companies_vessel_approvals.notify", "Vessel / Boat Approval Required", "Vessel / Boat",
        "%<resource>s (%<company>s) is waiting for approval."
      ],
      vessel_amendment_required: [
        :fishermen, "Vessel / Boat Amendment Required", "Vessel / Boat", "%<resource>s requires an amendment."
      ],
      vessel_approved: [:fishermen, "Vessel / Boat Approved", "Vessel / Boat", "%<resource>s has been approved."],
      fishing_gear_review_required: [
        "companies_vessel_approvals.notify", "Fishing Gear Approval Required", "Fishing Gear",
        "%<resource>s (%<company>s) is waiting for approval."
      ],
      fishing_gear_amendment_required: [
        :fishermen, "Fishing Gear Amendment Required", "Fishing Gear", "%<resource>s requires an amendment."
      ],
      crew_review_required: [
        "companies_crew_approvals.notify", "Crew Approval Required", "Crew",
        "%<resource>s (%<company>s) is waiting for approval."
      ],
      crew_amendment_required: [
        :fishermen, "Crew Amendment Required", "Crew", "%<resource>s requires an amendment."
      ],
      crew_approved: [:fishermen, "Crew Approved", "Crew", "%<resource>s has been approved."],
      document_review_required: [
        "companies_document_approvals.notify", "Document Approval Required", "Document",
        "%<resource>s (%<company>s) is waiting for approval."
      ],
      document_amendment_required: [
        :fishermen, "Document Amendment Required", "Document", "%<resource>s requires an amendment."
      ],
      document_approved: [:fishermen, "Document Approved", "Document", "%<resource>s has been approved."]
    }.freeze

    def self.call(...) = new.call(...)

    def call(event:, resource:)
      recipients, title, resource_label, message_template = EVENTS.fetch(event.to_sym)
      PublishToUsers.call(
        users: recipients_for(recipients, resource),
        attributes: notification_attributes(event, resource, title, resource_label, message_template),
        resource:
      )
    end

    private

    def recipients_for(recipients, resource)
      return OfficerRecipients.call(recipients) unless recipients == :fishermen

      FishermanRecipients.call(company_profile_id: resource.company_profile_id)
    end

    def notification_attributes(event, resource, title, resource_label, message_template)
      company = company_name(resource.company_profile)
      body = format(message_template, resource: resource_name(resource), company:)
      {
        notification_type: "profiling.#{event}",
        title:,
        message: "#{resource_label} #{body}",
        metadata: resource_metadata(resource)
      }
    end

    def resource_metadata(resource)
      {
        company_profile_id: resource.company_profile_id,
        resource_id: resource.id,
        resource_type: resource.class.base_class.name,
        amendment_remarks: resource.amendment_remarks
      }
    end

    def resource_name(resource)
      case resource
      when CompaniesVessel then resource.vessel_name
      when CompaniesFishingGear then fishing_gear_name(resource)
      when CompaniesCrew then resource.crew_name
      when CompaniesDocument then resource.document_type.humanize
      end
    end

    # Individual fishermen have no company name.
    def company_name(company_profile)
      company_profile.company_name.presence || company_profile.profile_number
    end

    def fishing_gear_name(resource)
      resource.local_name.presence || resource.fishing_gear_name || resource.fishing_gear.name
    end
  end
end
