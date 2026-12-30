module Api
  module V1
    class ProfilesController < ApplicationController
      def locale
        case Users::UpdateLocale.call(current_user, locale_param)
        in Success(user)
          render_locale_updated(user)
        in Failure(user)
          render_locale_invalid(user)
        end
      end

      # The first agreement counts, so agreeing again keeps its date. touch skips validations on purpose: unrelated
      # invalid data on an old account must not keep its owner behind the pop-up.
      def accept_terms
        current_user.touch(:terms_accepted_at) unless current_user.terms_accepted_at? # rubocop:disable Rails/SkipsModelValidations
        render json: { status: "success", data: { terms_accepted_at: current_user.terms_accepted_at } }
      end

      private

      def locale_param
        params.expect(:locale)
      end

      def render_locale_updated(user)
        render json: {
          status: "success",
          message: "Language preference updated",
          data: { preferred_locale: user.preferred_locale }
        }, status: :ok
      end

      def render_locale_invalid(user)
        render json: {
          status: "fail",
          message: "Validation failed",
          data: { preferred_locale: user.errors[:preferred_locale] }
        }, status: :unprocessable_content
      end
    end
  end
end
