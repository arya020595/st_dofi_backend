require "test_helper"

class Notifications::ProfilingPublisherTest < ActiveSupport::TestCase
  test "sends a vessel amendment notification with remarks to the default profile owner" do
    vessel = create(:companies_vessel)
    owner = create_fisherman_recipient(vessel.company_profile, default_owner: true)
    create_fisherman_recipient(vessel.company_profile)
    vessel.request_amendment!(remarks: "Please attach the current vessel licence.")

    Notifications::ProfilingPublisher.call(event: :vessel_amendment_required, resource: vessel)

    notification = owner.notifications.sole

    assert_equal "profiling.vessel_amendment_required", notification.notification_type
    assert_equal vessel.id, notification.resource_id
    assert_equal "Please attach the current vessel licence.", notification.metadata["amendment_remarks"]
  end

  test "sends vessel, crew, and document approval notifications to the default profile owner" do
    company_profile = create(:company_profile)
    owner = create_fisherman_recipient(company_profile, default_owner: true)
    vessel = create(:companies_vessel, company_profile:)
    crew = create(:companies_crew, company_profile:)
    document = create(:companies_document, company_profile:)

    Notifications::ProfilingPublisher.call(event: :vessel_approved, resource: vessel)
    Notifications::ProfilingPublisher.call(event: :crew_approved, resource: crew)
    Notifications::ProfilingPublisher.call(event: :document_approved, resource: document)

    assert_equal %w[profiling.crew_approved profiling.document_approved profiling.vessel_approved],
                 owner.notifications.order(:notification_type).pluck(:notification_type)
    assert_equal "Vessel / Boat #{vessel.vessel_name} has been approved.",
                 owner.notifications.find_by!(resource_type: "CompaniesVessel", resource_id: vessel.id).message
  end

  # event => [factory, permission that subscribes a role to it]
  REVIEW_EVENTS = {
    vessel_review_required: [:companies_vessel, "companies_vessel_approvals.notify"],
    fishing_gear_review_required: [:companies_fishing_gear, "companies_vessel_approvals.notify"],
    crew_review_required: [:companies_crew, "companies_crew_approvals.notify"],
    document_review_required: [:companies_document, "companies_document_approvals.notify"]
  }.freeze

  REVIEW_EVENTS.each do |event, (factory, permission_code)|
    test "#{event} goes only to officers whose role has #{permission_code}" do
      resource = create(factory)
      reviewer = create_admin_recipient(permission_code)
      create_admin_recipient(permission_code.sub("notify", "approve"))
      create_admin_recipient("manifest_approvals.notify")
      create_fisherman_recipient(resource.company_profile, default_owner: true)

      Notifications::ProfilingPublisher.call(event:, resource:)

      assert_equal [[reviewer.id, "profiling.#{event}", resource.id]],
                   Notification.pluck(:user_id, :notification_type, :resource_id)
    end
  end

  test "a review notification names the company, or the profile number when there is none" do
    reviewer = create_admin_recipient("companies_crew_approvals.notify")
    crew = create(:companies_crew, crew_name: "Ali")
    crew.company_profile.company_name = "ABC Sdn Bhd"
    Notifications::ProfilingPublisher.call(event: :crew_review_required, resource: crew)
    crew.company_profile.assign_attributes(company_name: nil, profile_number: "PRF-1")
    Notifications::ProfilingPublisher.call(event: :crew_review_required, resource: crew)

    assert_equal ["Crew Ali (ABC Sdn Bhd) is waiting for approval.", "Crew Ali (PRF-1) is waiting for approval."],
                 reviewer.notifications.order(:created_at).pluck(:message)
  end

  private

  def create_fisherman_recipient(company_profile, default_owner: false)
    role = create(:role, :fisherman, company_profile:, is_default: default_owner,
                                     name: default_owner ? "Owner" : "Crew Role")
    create(:user, role:, company_profile:, fisherman_status: "active", registration_type: "Commercial",
                  ic_number: "01-#{SecureRandom.random_number(10**8).to_s.rjust(8, '0')}",
                  claimed_at: Time.current, brunei_id_verified_at: Time.current)
  end
end
