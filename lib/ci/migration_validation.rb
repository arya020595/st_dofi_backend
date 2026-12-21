require "open3"
require "pathname"
require "tmpdir"

module Ci
  class MigrationValidation
    def self.call = new.call

    def call
      original_schema = ENV.fetch("SCHEMA", nil)

      begin
        ENV.delete("SCHEMA")
        validate_from_base_schema
      ensure
        ENV["SCHEMA"] = original_schema
      end
    end

    private

    def validate_from_base_schema
      base_commit = resolve_base_commit
      database_configs = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env)

      Dir.mktmpdir("dofi-ci-schema") do |directory|
        schema_overrides = base_schema_overrides(database_configs, base_commit, directory)
        validate_new_migration_versions(database_configs, schema_overrides, base_commit)
        migrate_databases(database_configs, schema_overrides)
      end
    end

    def resolve_base_commit
      base_ref = ENV.fetch("CI_MIGRATION_BASE_REF", "HEAD^")
      commit, error, status = Open3.capture3("git", "rev-parse", "--verify", "#{base_ref}^{commit}")
      raise "Unable to resolve migration base #{base_ref}: #{error}" unless status.success?

      commit.strip
    end

    def base_schema_overrides(database_configs, base_commit, directory)
      database_configs.to_h do |database_config|
        [database_config.name, base_schema_override(database_config, base_commit, directory)]
      end
    end

    def base_schema_override(database_config, base_commit, directory)
      schema_path = ActiveRecord::Tasks::DatabaseTasks.schema_dump_path(database_config)
      return unless schema_path

      schema_contents = base_schema_contents(schema_path, base_commit)
      version = schema_contents[/version:\s*([\d_]+)/, 1]&.delete("_")
      raise "Unable to determine schema version from #{schema_path}" unless version

      override = File.join(directory, "#{database_config.name}_#{File.basename(schema_path)}")
      File.write(override, schema_contents)
      { path: override, version: version.to_i }
    end

    def base_schema_contents(schema_path, base_commit)
      schema_path = Rails.root.join(schema_path) unless Pathname.new(schema_path).absolute?
      git_path = Pathname.new(schema_path).relative_path_from(Rails.root).to_s
      contents, error, status = Open3.capture3("git", "show", "#{base_commit}:#{git_path}")
      raise "Unable to read #{git_path} at #{base_commit}: #{error}" unless status.success?

      contents
    end

    def validate_new_migration_versions(database_configs, schema_overrides, base_commit)
      added_migration_paths(base_commit).each do |path|
        validate_new_migration_version(path, database_configs, schema_overrides)
      end
    end

    def added_migration_paths(base_commit)
      paths, error, status =
        Open3.capture3("git", "diff", "--diff-filter=A", "--name-only", base_commit, "HEAD", "--",
                       "db/migrate", "db/queue_migrate", "db/cache_migrate", "db/cable_migrate")
      raise "Unable to find added migrations: #{error}" unless status.success?

      paths.lines(chomp: true)
    end

    def validate_new_migration_version(path, database_configs, schema_overrides)
      database_config = database_config_for(path, database_configs)
      schema = schema_overrides[database_config.name] if database_config
      version = File.basename(path)[/\A(\d+)_/, 1]&.to_i
      return unless schema && version && version <= schema[:version]

      raise "New migration #{path} (#{version}) is not newer than the base schema " \
            "(#{schema[:version]}). Rails would skip it; use a timestamp newer than the base schema."
    end

    def database_config_for(migration_path, database_configs)
      database_configs.find do |config|
        migration_paths_for(config).any? do |path|
          path = Rails.root.join(path) unless Pathname.new(path).absolute?
          relative_path = Pathname.new(path).relative_path_from(Rails.root).to_s
          relative_path == File.dirname(migration_path)
        end
      end
    end

    def migration_paths_for(database_config)
      paths = database_config.migrations_paths || ActiveRecord::Tasks::DatabaseTasks.migrations_paths
      Array(paths)
    end

    def migrate_databases(database_configs, schema_overrides)
      database_configs.each do |database_config|
        Rake::Task["db:drop:#{database_config.name}"].invoke
        Rake::Task["db:create:#{database_config.name}"].invoke
        apply_schema_override(schema_overrides[database_config.name]&.fetch(:path))
        Rake::Task["db:migrate:#{database_config.name}"].invoke
      end
    end

    def apply_schema_override(schema_path)
      if schema_path
        ENV["SCHEMA"] = schema_path
      else
        ENV.delete("SCHEMA")
      end
    end
  end
end
