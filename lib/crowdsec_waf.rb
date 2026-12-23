# frozen_string_literal: true

require "net/http/persistent"
require "openssl"
require "stringio"

module Rack
  class CrowdsecWaf
    SKIP = %w[HOST CONNECTION KEEP_ALIVE PROXY_CONNECTION PROXY_AUTHORIZATION
              PROXY_AUTHENTICATE TE TRAILER TRANSFER_ENCODING UPGRADE EXPECT
              CONTENT_LENGTH CONTENT_TYPE VERSION].freeze

    def initialize(app, api_key: ENV.fetch("CROWDSEC_API_KEY"),
                        url: ENV.fetch("CROWDSEC_APPSEC_URL", "http://127.0.0.1:7422/"))
      @app = app
      @url = URI.parse(url)
      unless @url.is_a?(URI::HTTP) && @url.host && !@url.userinfo && !@url.fragment
        raise ArgumentError, "Invalid CrowdSec endpoint"
      end
      raise ArgumentError, "Invalid CrowdSec key" if api_key.to_s.strip.empty? || api_key.match?(/[\r\n]/)

      @api_key = api_key
      @http = Net::HTTP::Persistent.new(name: "rack-crowdsec-waf", proxy: nil)
      @http.open_timeout = 1
      @http.read_timeout = @http.write_timeout = 3
      @http.max_retries = 0
    end

    def call(env)
      status = check(env)
      return [status, { "cache-control" => "no-store" }, []] unless status == 200

      @app.call(env)
    end

    private

    def check(env)
      input = env["rack.input"]
      body = input&.read.to_s
      if input&.respond_to?(:rewind)
        input.rewind
      elsif input
        env["rack.input"] = StringIO.new(body)
      end

      klass = body.empty? ? Net::HTTP::Get : Net::HTTP::Post
      request = klass.new(@url.request_uri, headers(env))
      unless body.empty?
        request.body = body
        request.content_type ||= "application/octet-stream"
      end

      @http.request(@url, request).code.to_i
    rescue Timeout::Error, SocketError, IOError, SystemCallError, OpenSSL::SSL::SSLError,
           Net::HTTP::Persistent::Error, Net::HTTPBadResponse, Net::ProtocolError
      500
    end

    def headers(env)
      result = {}
      env.each do |key, value|
        next unless key.start_with?("HTTP_") && value.is_a?(String)

        name = key.delete_prefix("HTTP_").upcase
        next if SKIP.include?(name) || name.start_with?("X_CROWDSEC_APPSEC_")

        result[name.tr("_", "-")] = value
      end
      result["Content-Type"] = env["CONTENT_TYPE"] if env["CONTENT_TYPE"]

      path = env["REQUEST_URI"]
      if path.to_s.empty?
        path = env["SCRIPT_NAME"].to_s + env["PATH_INFO"].to_s
        path += "?" + env["QUERY_STRING"] unless env["QUERY_STRING"].to_s.empty?
      end
      version = env.fetch("SERVER_PROTOCOL", "HTTP/1.1").delete_prefix("HTTP/")
      version += ".0" unless version.include?(".")
      result.merge(
        "X-Crowdsec-Appsec-Ip" => (env["action_dispatch.remote_ip"] || env["REMOTE_ADDR"]).to_s,
        "X-Crowdsec-Appsec-Uri" => path,
        "X-Crowdsec-Appsec-Host" => env["HTTP_HOST"] || env["SERVER_NAME"],
        "X-Crowdsec-Appsec-Verb" => env.fetch("REQUEST_METHOD"),
        "X-Crowdsec-Appsec-Api-Key" => @api_key,
        "X-Crowdsec-Appsec-User-Agent" => env["HTTP_USER_AGENT"].to_s,
        "X-Crowdsec-Appsec-Http-Version" => version.delete(".")
      )
    end
  end
end
