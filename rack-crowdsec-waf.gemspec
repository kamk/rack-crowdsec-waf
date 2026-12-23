# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "rack-crowdsec-waf"
  spec.version = "0.1.0"
  spec.authors = ["Kamil Kukura", "OpenAI Codex"]
  spec.summary = "Rack middleware for the CrowdSec web application firewall"

  spec.required_ruby_version = ">= 3.0"
  spec.files = Dir["lib/**/*.rb", "README*", "LICENSE*"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rack", ">= 2.2", "< 4"
  spec.add_dependency "net-http-persistent", "~> 4.0", ">= 4.0.8"
  spec.add_development_dependency "minitest", "~> 6.0"
  spec.add_development_dependency "minitest-mock", "~> 5.27"
end
