require "test_helper"

# Officers whose role has the matching Notify permission learn about profiling records a fisherman adds or sends back
# for review. Goes through the real endpoints, so it also covers the controllers handing the acting user on.
class ProfilingReviewNotificationsTest < ActionDispatch::IntegrationTest
  setup do
    manifest = create(:manifest)
    @company_profile = manifest.company_profile
    @fisherman_headers = fisherman_headers_for(manifest, permission_codes: [])
    @officer_headers = officer_headers_for(
      permission_codes: %w[company_profiles.list company_profiles.view company_profiles.create company_profiles.update]
    )
    @vessel_reviewer = create_admin_recipient("companies_vessel_approvals.notify")
    @crew_reviewer = create_admin_recipient("companies_crew_approvals.notify")
    @document_reviewer = create_admin_recipient("companies_document_approvals.notify")
  end

  test "a fisherman adding a record notifies its reviewers only" do
    create_one_of_each(as: :fisherman)

    assert_equal({ vessel: %w[profiling.fishing_gear_review_required profiling.vessel_review_required],
                   crew: %w[profiling.crew_review_required],
                   document: %w[profiling.document_review_required] }, received)
  end

  test "an officer adding a record notifies nobody" do
    assert_no_difference("Notification.count") { create_one_of_each(as: :admin) }
  end

  test "a fisherman editing reviewed records notifies once, not again while they are still pending" do
    records = reviewed_records

    2.times { update_each(records, as: :fisherman) }

    assert_equal({ vessel: %w[profiling.fishing_gear_review_required profiling.vessel_review_required],
                   crew: %w[profiling.crew_review_required],
                   document: %w[profiling.document_review_required] }, received)
  end

  test "an officer editing reviewed records notifies nobody" do
    records = reviewed_records

    assert_no_difference("Notification.count") { update_each(records, as: :admin) }
  end

  private

  def received
    { vessel: @vessel_reviewer, crew: @crew_reviewer, document: @document_reviewer }.transform_values do |user|
      user.notifications.pluck(:notification_type).sort
    end
  end

  def create_one_of_each(as:)
    vessel = create(:companies_vessel, company_profile: @company_profile)
    send_request(:post, "vessels", { vessel: { vessel_name: "KM Baru", boat_number: "BN 9001" } }, as:)
    send_request(:post, "vessels/#{vessel.id}/fishing_gears",
                 { fishing_gear: { fishing_gear_id: create(:fishing_gear).id, quantity: 1 } }, as:)
    send_request(:post, "crews", { crew: crew_attributes }, as:)
    send_request(:post, "documents", { document: { document_type: "white_card", file: pdf } }, as:)
  end

  def crew_attributes
    attributes_for(:companies_crew).merge(position_id: create(:position).id)
  end

  def reviewed_records
    vessel = create(:companies_vessel, :approved, company_profile: @company_profile)
    { vessel:, crew: create(:companies_crew, :approved, company_profile: @company_profile),
      fishing_gear: create(:companies_fishing_gear, company_profile: @company_profile,
                                                    approval_status: "amendment_required",
                                                    companies_vessel: create(:companies_vessel,
                                                                             company_profile: @company_profile)),
      document: create(:companies_document, :approved, company_profile: @company_profile) }
  end

  def update_each(records, as:)
    gear = records.fetch(:fishing_gear)
    send_request(:patch, "vessels/#{records.fetch(:vessel).id}", { vessel: { capacity: 12 } }, as:)
    send_request(:patch, "vessels/#{gear.companies_vessel_id}/fishing_gears/#{gear.id}",
                 { fishing_gear: { quantity: 3 } }, as:)
    send_request(:patch, "crews/#{records.fetch(:crew).id}", { crew: { crew_name: "Renamed" } }, as:)
    send_request(:patch, "documents/#{records.fetch(:document).id}", { document: { file: pdf } }, as:)
  end

  def send_request(verb, path, params, as:)
    headers = as == :fisherman ? @fisherman_headers : @officer_headers
    public_send(verb, "/api/v1/#{as}/company_profiles/#{@company_profile.id}/#{path}", params:, headers:)

    assert_response :success, response.body
  end

  def pdf = fixture_file_upload("sample.pdf", "application/pdf")
end
