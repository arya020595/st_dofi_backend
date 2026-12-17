module Api
  module V1
    module Fisherman
      class CrewsController < ApplicationController
        include RansackSearchable

        def index
          authorize CompaniesCrew, policy_class: CompanyProfilePolicy
          result = apply_ransack_search(manifest_crews, default_sort: "crew_name asc")
          pagy, records = pagy(:offset, result)
          at_sea_ids = ::Manifests::CrewAtSeaQuery.call(scope: manifest_crews).ids

          render json: { status: "success",
                         data: CompaniesCrewBlueprint.render_as_hash(records, view: :picker, at_sea_ids: at_sea_ids),
                         meta: pagination_meta(pagy) }
        end

        private

        def manifest_crews
          current_user.company_profile.companies_crews.kept.where(approval_status: "approved")
        end
      end
    end
  end
end
