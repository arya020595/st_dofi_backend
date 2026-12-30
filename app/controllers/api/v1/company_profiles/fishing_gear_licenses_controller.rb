module Api
  module V1
    module CompanyProfiles
      class FishingGearLicensesController < ApplicationController
        include RansackSearchable

        before_action :set_company_profile, only: %i[index create update]

        # The "Past Applications" tab: only licenses that have expired.
        def index
          authorize FishingGearLicense, policy_class: CompanyProfilePolicy
          result = apply_ransack_search(@company_profile.fishing_gear_licenses.expired,
                                        default_sort: "expiry_date desc")
          pagy, records = pagy(:offset, result)
          render json: { status: "success", data: FishingGearLicenseBlueprint.render_as_hash(records),
                         meta: pagination_meta(pagy) }
        end

        def create
          authorize FishingGearLicense, policy_class: CompanyProfilePolicy

          case FishingGearLicenses::Renew.call(@company_profile, license_params)
          in Success(license)
            render json: { status: "success", data: FishingGearLicenseBlueprint.render_as_hash(license) },
                   status: :created
          in Failure(company_profile)
            render json: { status: "fail", errors: company_profile.errors.full_messages },
                   status: :unprocessable_content
          end
        end

        def update
          license = @company_profile.fishing_gear_licenses.find(params.expect(:id))
          authorize license, policy_class: CompanyProfilePolicy

          case FishingGearLicenses::Correct.call(license, license_params)
          in Success(license)
            render json: { status: "success", data: FishingGearLicenseBlueprint.render_as_hash(license) }
          in Failure(record)
            render json: { status: "fail", errors: record.errors.full_messages }, status: :unprocessable_content
          end
        end

        # 200 even when some rows failed: the others are saved (unless dry_run), and failed_rows lists what to fix.
        def bulk_renew
          authorize FishingGearLicense, :create?, policy_class: CompanyProfilePolicy

          scope = policy_scope(CompanyProfile)
          case FishingGearLicenses::BulkRenew.call(bulk_params, scope:, dry_run: dry_run?)
          in Success(report)
            render json: { status: "success", data: report }
          in Failure(errors:)
            render json: { status: "fail", errors: errors }, status: :unprocessable_content
          end
        end

        private

        def set_company_profile
          @company_profile = policy_scope(CompanyProfile).find(params.expect(:company_profile_id))
        end

        def license_params = params.expect(fishing_gear_license: FishingGearLicense::DETAILS)

        def bulk_params = params.expect(licenses: [FishingGearLicenses::BulkRenew::ROW_KEYS])

        def dry_run? = ActiveModel::Type::Boolean.new.cast(params[:dry_run])
      end
    end
  end
end
