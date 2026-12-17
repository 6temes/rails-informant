require "test_helper"
require "net/http"

class RailsInformant::ConfigurationTest < ActiveSupport::TestCase
  test "capture_user_email defaults to false" do
    config = RailsInformant::Configuration.new
    assert_equal false, config.capture_user_email
  end

  test "capture_user_email can be enabled" do
    config = RailsInformant::Configuration.new
    config.capture_user_email = true
    assert_equal true, config.capture_user_email
  end

  test "notifiers returns empty array when nothing configured" do
    config = RailsInformant::Configuration.new
    config.slack_webhook_url = nil
    config.webhook_url = nil

    assert_equal [], config.notifiers
  end

  test "notifiers includes Slack when slack_webhook_url configured" do
    config = RailsInformant::Configuration.new
    config.slack_webhook_url = "https://hooks.slack.com/test"
    config.webhook_url = nil

    assert_equal 1, config.notifiers.size
    assert_kind_of RailsInformant::Notifiers::Slack, config.notifiers.first
  end

  test "notifiers includes Webhook when webhook_url configured" do
    config = RailsInformant::Configuration.new
    config.webhook_url = "https://example.com/webhook"
    config.slack_webhook_url = nil

    assert_equal 1, config.notifiers.size
    assert_kind_of RailsInformant::Notifiers::Webhook, config.notifiers.first
  end

  test "add_notifier appends custom notifier" do
    config = RailsInformant::Configuration.new
    config.slack_webhook_url = nil
    config.webhook_url = nil
    custom = Object.new
    config.add_notifier custom

    assert_equal [ custom ], config.notifiers
  end

  test "custom notifiers appear after built-in notifiers" do
    config = RailsInformant::Configuration.new
    config.slack_webhook_url = "https://hooks.slack.com/test"
    config.webhook_url = nil
    custom = Object.new
    config.add_notifier custom

    notifiers = config.notifiers
    assert_equal 2, notifiers.size
    assert_kind_of RailsInformant::Notifiers::Slack, notifiers.first
    assert_same custom, notifiers.last
  end

  test "multiple custom notifiers can be registered" do
    config = RailsInformant::Configuration.new
    config.slack_webhook_url = nil
    config.webhook_url = nil
    first = Object.new
    second = Object.new
    config.add_notifier first
    config.add_notifier second

    assert_equal [ first, second ], config.notifiers
  end

  test "reads api_token from ENV" do
    ENV["INFORMANT_API_TOKEN"] = "env-token-00112233445566778899aabb"
    config = RailsInformant::Configuration.new
    assert_equal "env-token-00112233445566778899aabb", config.api_token
  ensure
    ENV.delete("INFORMANT_API_TOKEN")
  end

  test "capture_errors defaults to true" do
    config = RailsInformant::Configuration.new
    assert_equal true, config.capture_errors
  end

  test "capture_errors reads false from ENV" do
    ENV["INFORMANT_CAPTURE_ERRORS"] = "false"
    config = RailsInformant::Configuration.new
    assert_equal false, config.capture_errors
  ensure
    ENV.delete("INFORMANT_CAPTURE_ERRORS")
  end

  test "capture_runner_errors defaults to true" do
    config = RailsInformant::Configuration.new
    assert_equal true, config.capture_runner_errors
  end

  test "capture_runner_errors reads false from ENV" do
    ENV["INFORMANT_CAPTURE_RUNNER_ERRORS"] = "false"
    config = RailsInformant::Configuration.new
    assert_equal false, config.capture_runner_errors
  ensure
    ENV.delete("INFORMANT_CAPTURE_RUNNER_ERRORS")
  end

  test "capture_browser_errors defaults to false" do
    assert_equal false, RailsInformant::Configuration.new.capture_browser_errors
  end

  test "capture_browser_errors reads true from ENV" do
    ENV["INFORMANT_CAPTURE_BROWSER_ERRORS"] = "true"
    assert_equal true, RailsInformant::Configuration.new.capture_browser_errors
  ensure
    ENV.delete("INFORMANT_CAPTURE_BROWSER_ERRORS")
  end

  test "browser_inline_scripts defaults to true" do
    assert_equal true, RailsInformant::Configuration.new.browser_inline_scripts
  end

  test "browser_inline_scripts reads false from ENV" do
    ENV["INFORMANT_BROWSER_INLINE_SCRIPTS"] = "false"
    assert_equal false, RailsInformant::Configuration.new.browser_inline_scripts
  ensure
    ENV.delete("INFORMANT_BROWSER_INLINE_SCRIPTS")
  end

  test "browser_require_user defaults to false" do
    assert_equal false, RailsInformant::Configuration.new.browser_require_user
  end

  test "browser_require_user reads true from ENV" do
    ENV["INFORMANT_BROWSER_REQUIRE_USER"] = "true"
    assert_equal true, RailsInformant::Configuration.new.browser_require_user
  ensure
    ENV.delete("INFORMANT_BROWSER_REQUIRE_USER")
  end

  test "browser_new_group_limit defaults to 50" do
    assert_equal 50, RailsInformant::Configuration.new.browser_new_group_limit
  end

  test "browser_new_group_limit reads an integer from ENV" do
    ENV["INFORMANT_BROWSER_NEW_GROUP_LIMIT"] = "120"
    assert_equal 120, RailsInformant::Configuration.new.browser_new_group_limit
  ensure
    ENV.delete("INFORMANT_BROWSER_NEW_GROUP_LIMIT")
  end

  test "retention_days reads from ENV" do
    ENV["INFORMANT_RETENTION_DAYS"] = "90"
    config = RailsInformant::Configuration.new
    assert_equal 90, config.retention_days
  ensure
    ENV.delete("INFORMANT_RETENTION_DAYS")
  end

  test "ignored_exceptions reads comma-separated list from ENV" do
    ENV["INFORMANT_IGNORED_EXCEPTIONS"] = "MyApp::NotFound, MyApp::Forbidden"
    config = RailsInformant::Configuration.new
    assert_equal [ "MyApp::NotFound", "MyApp::Forbidden" ], config.ignored_exceptions
  ensure
    ENV.delete("INFORMANT_IGNORED_EXCEPTIONS")
  end

  test "app_name returns ENV value when set" do
    ENV["INFORMANT_APP_NAME"] = "EnvApp"
    config = RailsInformant::Configuration.new
    assert_equal "EnvApp", config.app_name
  ensure
    ENV.delete("INFORMANT_APP_NAME")
  end

  test "app_name returns explicit config over ENV" do
    ENV["INFORMANT_APP_NAME"] = "EnvApp"
    config = RailsInformant::Configuration.new
    config.app_name = "ExplicitApp"
    assert_equal "ExplicitApp", config.app_name
  ensure
    ENV.delete("INFORMANT_APP_NAME")
  end

  test "app_name auto-detects from Rails.application" do
    config = RailsInformant::Configuration.new
    assert_equal "Dummy", config.app_name
  end

  test "app_name falls back to App when Rails.application is nil" do
    Rails.stubs(:application).returns(nil)
    config = RailsInformant::Configuration.new
    assert_equal "App", config.app_name
  end

  test "app_name treats empty string as unset" do
    config = RailsInformant::Configuration.new
    config.app_name = ""
    assert_equal "Dummy", config.app_name
  end

  test "custom notifiers survive config reset" do
    RailsInformant.config.slack_webhook_url = nil
    RailsInformant.config.webhook_url = nil

    custom = Object.new
    RailsInformant.config.add_notifier custom

    assert_includes RailsInformant.config.notifiers, custom
  end
end
