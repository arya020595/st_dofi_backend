# Who is limited, and how much: see docs/api/rate-limiting.md.
class Rack::Attack
  # Use the Rails cache (Solid Cache) as the throttle store.
  Rack::Attack.cache.store = Rails.cache

  ATTACHMENTS_PATH = "/api/v1/attachments/".freeze
  HEALTH_PATH = "/up".freeze
  # Also matches the "sign_in.json" and trailing-slash spellings, which reach the same action.
  SIGN_IN_PATH = %r{\A/api/v1/auth/sign_in(\.\w+)?/?\z}
  ACCOUNT_ENV_KEY = "dofi.rate_limit.account".freeze

  # The frontend and Docker poll it to learn whether the API is reachable; a 429 would read as an outage.
  safelist("health check") { |req| req.path == HEALTH_PATH }

  # A signed-in request counts against its account, not its address: in production many users share one address
  # (the office's NAT), so an address does not stand for a person.
  throttle("req/account", limit: 1200, period: 5.minutes) do |req|
    account_id(req) unless attachment?(req)
  end

  # A list page loads one request per thumbnail, so files have their own budget.
  throttle("attachments/account", limit: 1500, period: 5.minutes) do |req|
    account_id(req) if attachment?(req)
  end

  # Requests without a valid token have nothing but the address to go by. It is shared, so this is a flood ceiling.
  throttle("req/ip", limit: 3000, period: 5.minutes) do |req|
    req.ip unless account_id(req)
  end

  # Sign-in: per username against password guessing and directory lockout, per address against guessing across names.
  throttle("logins/ip", limit: 60, period: 1.minute) do |req|
    req.ip if sign_in_attempt?(req)
  end

  throttle("logins/username", limit: 10, period: 1.minute) do |req|
    attempted_username(req) if sign_in_attempt?(req)
  end

  def self.attachment?(req) = req.path.start_with?(ATTACHMENTS_PATH)

  def self.sign_in_attempt?(req) = req.post? && req.path.match?(SIGN_IN_PATH)

  # The account a request is signed in as, or nil. Only a token that we signed and that has not expired counts, so a
  # made-up token can neither open a new budget nor spend someone else's. There is no database lookup: a revoked
  # token still counts against its account until it expires, and the request itself is then refused with 401.
  def self.account_id(req)
    return req.env[ACCOUNT_ENV_KEY] if req.env.key?(ACCOUNT_ENV_KEY)

    token = Warden::JWTAuth::HeaderParser.from_env(req.env)
    req.env[ACCOUNT_ENV_KEY] = token && Warden::JWTAuth::TokenDecoder.new.call(token)["sub"]
  rescue JWT::DecodeError
    req.env[ACCOUNT_ENV_KEY] = nil
  end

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

# Retry-After says how many seconds are left in the window that was used up, so a client can wait instead of retrying
# at once (RFC 6585 and RFC 9110).
Rack::Attack.throttled_responder = lambda do |request|
  window = request.env["rack.attack.match_data"]
  retry_after = window[:period] - (window[:epoch_time] % window[:period])

  [
    429,
    { "content-type" => "application/json", "retry-after" => retry_after.to_s },
    [{ status: "fail", message: "Too many requests. Please try again later." }.to_json]
  ]
end
