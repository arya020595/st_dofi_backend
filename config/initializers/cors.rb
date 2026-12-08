# Be sure to restart your server when you modify this file.

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins ENV.fetch("CORS_ORIGINS", "").split(",").map(&:strip)

    resource "*",
             headers: :any,
             expose: %w[Authorization Content-Disposition Retry-After],
             methods: %i[get post put patch delete options head],
             credentials: false
  end
end
