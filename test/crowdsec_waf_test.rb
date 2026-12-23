# frozen_string_literal: true

require "minitest/autorun"
gem "minitest-mock"
require "minitest/mock"
require "rack/mock"
require "rack-crowdsec-waf"

class CrowdsecWafTest < Minitest::Test
  def setup
    app = lambda do |env|
      @called = true
      [201, {}, [env["rack.input"].read]]
    end
    @http = Net::HTTP::Persistent.new
    @middleware = Net::HTTP::Persistent.stub(:new, @http) do
      Rack::CrowdsecWaf.new(app, api_key: "test-key", url: "http://localhost:7422/check")
    end
    @env = Rack::MockRequest.env_for("https://example.org/items?q=1", method: "PUT", input: "payload")
  end

  def call_with_appsec(status)
    respond = lambda do |uri, request|
      assert_equal "http://localhost:7422/check", uri.to_s
      @request = request
      raise status if status.is_a?(Exception)

      Net::HTTPResponse.new("1.1", status.to_s, "")
    end
    @http.stub(:request, respond) { @middleware.call(@env) }
  end

  def test_allowed_request_preserves_body_and_uses_configured_key
    @env["HTTP_X_CROWDSEC_APPSEC_API_KEY"] = "client-key"
    assert_equal [201, {}, ["payload"]], call_with_appsec(200)
    assert_equal "POST", @request.method
    assert_equal "/check", @request.path
    assert_equal "payload", @request.body
    assert_equal "PUT", @request["X-Crowdsec-Appsec-Verb"]
    assert_equal "/items?q=1", @request["X-Crowdsec-Appsec-Uri"]
    assert_equal "test-key", @request["X-Crowdsec-Appsec-Api-Key"]
  end

  def test_non_rewindable_input_is_replaced
    @env["rack.input"] = Struct.new(:read).new("stream")
    assert_equal [201, {}, ["stream"]], call_with_appsec(200)
  end

  def test_blocked_request_never_reaches_app
    @env = Rack::MockRequest.env_for("/")
    assert_equal [403, { "cache-control" => "no-store" }, []], call_with_appsec(403)
    assert_equal "GET", @request.method
    refute @called
  end

  def test_persistent_connection_failure_fails_closed
    assert_equal 500, call_with_appsec(Net::HTTP::Persistent::Error.new).first
    refute @called
  end

  def test_timeout_fails_closed
    assert_equal [500, { "cache-control" => "no-store" }, []], call_with_appsec(Net::ReadTimeout.new)
    refute @called
  end
end
