# rack-crowdsec-waf

Rack middleware that sends incoming requests, including headers and bodies, to
CrowdSec AppSec for inspection. Only a `200` response passes the request to your
application. For any other response, the middleware returns the AppSec status
with an empty body. Connection failures and timeouts return `500`.

## Rails setup

Add the gem to your Rails application's `Gemfile` and run `bundle install`.
Adjust the path to your local checkout.

```ruby
gem "rack-crowdsec-waf", git: "https://github.com/kamk/rack-crowdsec-waf.git"
```

Set `CROWDSEC_API_KEY` in the Rails environment. If AppSec runs somewhere
other than `http://127.0.0.1:7422/`, set `CROWDSEC_APPSEC_URL` to its endpoint.

In `config/application.rb`, add this line inside your `Application` class so
the middleware can use the client IP determined by Rails.

```ruby
config.middleware.insert_after ActionDispatch::RemoteIp, Rack::CrowdsecWaf
```

Restart Rails and run `bin/rails middleware` to verify that `Rack::CrowdsecWaf`
appears immediately after `ActionDispatch::RemoteIp`.
