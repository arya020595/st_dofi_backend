class CompaniesVesselFishingGearApprovalPolicy < ApplicationPolicy
  def approve? = permitted?("approve")
  def request_amendment? = permitted?("request_amendment")
  def notify? = permitted?("notify")

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.kept
    end
  end

  private

  def permission_resource = "companies_vessel_approvals"
end
