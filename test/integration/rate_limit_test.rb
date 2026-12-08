require "test_helper"

# The limits themselves (config/initializers/rack_attack.rb). Production users share one address, so several people
# behind one IP must not lock each other out, while guessing one account's password stays limited.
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

  private

  def sign_in_as(username)
    post "/api/v1/auth/sign_in", params: { user: { username:, password: "wrong" } }, as: :json
    response.status
  end
end
