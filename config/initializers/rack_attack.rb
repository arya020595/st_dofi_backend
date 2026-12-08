class Rack::Attack
  # Use the Rails cache (Solid Cache) as the throttle store.
  Rack::Attack.cache.store = Rails.cache

  ATTACHMENTS_PATH = "/api/v1/attachments/".freeze
  # Also matches the "sign_in.json" and trailing-slash spellings, which reach the same action.
  SIGN_IN_PATH = %r{\A/api/v1/auth/sign_in(\.\w+)?/?\z}

  # Many people share one address: in production the users reach the system through a single network address. The
  # per-IP limits are therefore a flood ceiling for all of them together, not one person's budget. Guessing one
  # account's password is limited separately, by logins/username.
  throttle("req/ip", limit: 3000, period: 5.minutes) do |req|
    req.ip unless req.path.start_with?(ATTACHMENTS_PATH)
  end

  # A list page loads one authenticated request per thumbnail, so files get their own, higher limit and do not
  # use up the general budget.
  throttle("attachments/ip", limit: 6000, period: 5.minutes) do |req|
    req.ip if req.path.start_with?(ATTACHMENTS_PATH)
  end

  throttle("logins/ip", limit: 60, period: 1.minute) do |req|
    req.ip if sign_in_attempt?(req)
  end

  throttle("logins/username", limit: 10, period: 1.minute) do |req|
    attempted_username(req) if sign_in_attempt?(req)
  end

  def self.sign_in_attempt?(req) = req.post? && req.path.match?(SIGN_IN_PATH)

  # The username as Devise will read it (body or query string), without the case, spacing and domain prefix a person
  # may type, so "MPRT\Azri.Nizam" and "azri.nizam" share one budget. A body that cannot be parsed has no username;
  # logins/ip still counts it.
  def self.attempted_username(req)
    request = ActionDispatch::Request.new(req.env)
    user = request.request_parameters.merge(request.query_parameters)["user"]
    return unless user.is_a?(Hash)

    user["username"].to_s.scrub.strip.downcase.sub(%r{\A.*[\\/]}, "").presence
  rescue ActionDispatch::Http::Parameters::ParseError, ActionController::BadRequest
    nil
  end
end

Rack::Attack.throttled_responder = lambda do |_request|
  [
    429,
    { "Content-Type" => "application/json" },
    [{ status: "fail", message: "Too many requests. Please try again later." }.to_json]
  ]
end
