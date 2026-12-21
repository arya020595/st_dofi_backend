require_relative "../ci/migration_validation"

namespace :ci do
  desc "Validate migrations added since the base schema"
  task validate_migrations: :environment do
    Ci::MigrationValidation.call
  end
end
