source "https://rubygems.org"

ruby "3.4.13"

# Core
gem "bootsnap", require: false
gem "dotenv-rails"
gem "pg", "~> 1.6"
gem "puma", ">= 5.0"
gem "rails", "~> 8.1.3"
gem "tzinfo-data", platforms: %i[windows jruby]

# External read-only MySQL (ROCBN company registry, docs/rocbn/company-lookup.md). 2.11+ authenticates
# against MySQL 8's default caching_sha2_password over plain TCP; the client is vendored, so no OS packages.
gem "trilogy", "~> 2.11"

# Use the database-backed adapters for Rails.cache and Active Job (no Redis)
gem "solid_cache"
gem "solid_queue"

# Authentication / Authorization
gem "devise"
gem "devise-jwt"
gem "pundit"

# State machines
gem "aasm", "~> 5.5", ">= 5.5.2"

# Service layer (Railway-oriented programming)
gem "dry-monads", "~> 1.9"

# Serialization
gem "blueprinter"

# Search / Pagination
gem "pagy"
gem "ransack"

# Soft delete / Audit trail
gem "audited", "~> 5.8"
gem "discard", "~> 1.4"

# File storage
gem "aws-sdk-s3", require: false
gem "cloudinary"
gem "image_processing", "~> 2.3", ">= 2.3.1"
# image_processing 2 no longer pulls in its backend. Active Storage uses vips to analyze uploaded images.
gem "ruby-vips"

# Migration safety
gem "strong_migrations"

# CORS / Rate limiting
gem "rack-attack"
gem "rack-cors"

# PDF / Excel export
gem "caxlsx"
gem "caxlsx_rails"
gem "prawn"
gem "prawn-table"

# CSV master-data import (fishing_gears:import). A bundled gem since Ruby 3.4, so it has to be listed.
gem "csv"

# HTTP client (BruneiID integration)
gem "faraday"
gem "jwt"

# Active Directory (LDAPS) sign-in for internal staff
gem "net-ldap", "~> 0.19"

# Logging / Monitoring
gem "lograge"
gem "sentry-rails"
gem "sentry-ruby"

gem "bcrypt", "~> 3.1.22"

group :development, :test do
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"
  gem "factory_bot_rails"
  gem "faker"
  gem "minitest-reporters"
  gem "rubocop", require: false
  gem "rubocop-minitest", require: false
  gem "rubocop-rails", require: false
end

group :development do
  gem "annotaterb"
  gem "bullet"
  gem "kamal", require: false
  gem "net-ssh", "~> 7.3.10", require: false
  gem "thruster", require: false
end

gem "solid_cable", "~> 4.0"
