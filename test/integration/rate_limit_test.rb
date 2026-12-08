require "test_helper"

# The limits themselves (config/initializers/rack_attack.rb). Production users share one address, so several people
# behind one IP must not lock each other out, while guessing one account's password stays limited.
# Large budgets are used up by counting straight into the throttle's own key ("rule:who") instead of sending
# thousands of requests; the real requests around it prove the key is the one the rule uses.
class RateLimitTest < ActionDispatch::IntegrationTest
  setup do
    @store = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    freeze_time # the counters are per time window: do not let a test straddle two
  end

  teardown { Rack::Attack.cache.store = @store }

  test "different people behind one address do not share the ten attempts of one account" do
    statuses = Array.new(60) { |number| sign_in_as("officer.#{number}") }

    assert_equal [401], statuses.uniq
    assert_equal 429, sign_in_as("one.too.many"), "logins/ip still caps the address"
  end

  test "every spelling of one username shares one budget" do
    spellings = ["azri.nizam", "AZRI.NIZAM", " azri.nizam ", "mprt/azri.nizam", "MPRT\\Azri.Nizam"]

    assert_equal([401] * 10, (spellings * 2).map { sign_in_as(it) })
    assert_equal 429, sign_in_as("Azri.Nizam")
    assert_equal 401, sign_in_as("someone.else")
  end

  test "the username limit cannot be dodged through the query string or another spelling of the path" do
    10.times { sign_in_as("azri.nizam") }

    post "/api/v1/auth/sign_in?user[username]=azri.nizam&user[password]=wrong"

    assert_response :too_many_requests
    post "/api/v1/auth/sign_in.json", params: { user: { username: "azri.nizam", password: "wrong" } }, as: :json

    assert_response :too_many_requests
  end

  test "a body without a readable username is refused as before" do
    post "/api/v1/auth/sign_in", params: { user: "not-a-hash" }, as: :json

    assert_response :unauthorized
  end

  test "ordinary requests from one address are limited at 3000 in five minutes, not 300" do
    statuses = Array.new(301) { get("/api/v1/auth/me") }

    assert_equal [401], statuses.uniq
  end

  test "each signed-in person has their own budget, whoever else shares the address" do
    busy, quiet = Array.new(2) { create(:user) }

    assert_equal 200, me(busy)
    spend("req/account", busy.id, 1199)

    assert_equal 429, me(busy)
    assert_equal 200, me(quiet)
  end

  test "signed-in requests do not depend on the address budget" do
    user = create(:user)
    spend("req/ip", "127.0.0.1", 3000)

    assert_equal 429, get("/api/v1/auth/me")
    assert_equal 200, me(user)
  end

  test "files have their own budget" do
    user = create(:user)
    spend("req/account", user.id, 1200)

    assert_equal 429, me(user)
    assert_not_equal 429, get("/api/v1/attachments/unknown", headers: bearer(token_for(user)))
    spend("attachments/account", user.id, 1500)

    assert_equal 429, get("/api/v1/attachments/unknown", headers: bearer(token_for(user)))
  end

  test "a forged or expired token cannot spend the budget of the account it names" do
    user = create(:user)
    forged = JWT.encode({ sub: user.id, scp: "user", jti: user.jti, exp: 1.hour.from_now.to_i }, "x" * 64, "HS256")
    expired = token_for(user)
    spend("req/ip", "127.0.0.1", 3000)

    assert_equal 429, get("/api/v1/auth/me", headers: bearer(forged)), "counted by address"
    travel 2.days
    spend("req/ip", "127.0.0.1", 3000)

    assert_equal 429, get("/api/v1/auth/me", headers: bearer(expired)), "counted by address"
    assert_equal 200, me(user), "a fresh token is counted by account"
  end

  test "the health check is never limited" do
    spend("req/ip", "127.0.0.1", 3000)

    assert_equal 200, get("/up")
  end

  test "a 429 says how many seconds to wait" do
    travel_to Time.utc(2026, 1, 1, 12, 1, 15)
    user = create(:user)
    spend("req/account", user.id, 1200)
    me(user)

    assert_equal "225", response.headers["Retry-After"], "the five-minute window ends at 12:05:00"
    10.times { sign_in_as("azri.nizam") }

    assert_equal 429, sign_in_as("azri.nizam")
    assert_equal "45", response.headers["Retry-After"], "the one-minute window ends at 12:02:00"
  end

  private

  def token_for(user) = Warden::JWTAuth::UserEncoder.new.call(user, :user, nil).first

  def bearer(token) = { "Authorization" => "Bearer #{token}" }

  def me(user) = get("/api/v1/auth/me", headers: bearer(token_for(user)))

  def spend(rule, who, times)
    times.times { Rack::Attack.cache.count("#{rule}:#{who}", 5.minutes.to_i) }
  end

  def sign_in_as(username)
    post "/api/v1/auth/sign_in", params: { user: { username:, password: "wrong" } }, as: :json
    response.status
  end
end
