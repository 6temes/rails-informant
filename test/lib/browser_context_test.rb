require "test_helper"

class RailsInformant::BrowserContextTest < ActiveSupport::TestCase
  USER = { "class" => "User", "email" => "jane@example.com", "id" => 7 }.freeze

  setup do
    RailsInformant.stubs(:current_git_sha).returns("abc1234")
    @default_serializer = ActiveSupport::Messages::Codec.default_serializer
  end

  teardown do
    ActiveSupport::Messages::Codec.default_serializer = @default_serializer
  end

  test "a blob round-trips the user, request ID, revision and render time under either host serializer" do
    freeze_time

    %i[json marshal].each do |serializer|
      ActiveSupport::Messages::Codec.default_serializer = serializer

      context = RailsInformant::BrowserContext.verify(generate)

      assert_equal USER, context.user_context, serializer
      assert_equal "req-render", context.request_id
      assert_equal "abc1234", context.revision
      assert_equal Time.current, context.rendered_at
    end
  end

  test "a tampered blob or one that is not a string verifies to nil" do
    blob = generate
    tampered = blob.sub(/\A./) { it == "A" ? "B" : "A" }

    assert_nil RailsInformant::BrowserContext.verify(tampered)
    assert_nil RailsInformant::BrowserContext.verify(nil)
    assert_nil RailsInformant::BrowserContext.verify({ "user_context" => USER })
  end

  test "a blob rendered over 24 hours ago keeps its render time and revision but drops identity" do
    blob = travel_to(25.hours.ago) { generate }

    context = RailsInformant::BrowserContext.verify(blob)

    assert_in_delta 25.hours.ago, context.rendered_at, 1
    assert_equal "abc1234", context.revision
    assert_nil context.user_context
    assert_nil context.request_id
  end

  test "with browser_require_user on, a request with no user gets no context" do
    RailsInformant.config.browser_require_user = true

    [ nil, {}, { id: nil }, { id: "" } ].each do |user_context|
      assert_nil generate(user_context:), user_context.inspect
    end
  end

  test "with browser_require_user on, a context for a user verifies" do
    RailsInformant.config.browser_require_user = true

    assert_equal USER, RailsInformant::BrowserContext.verify(generate).user_context
  end

  test "with browser_require_user on, a context rendered for no user does not verify" do
    blobs = [ nil, {}, { id: nil } ].map { generate(user_context: it) }
    RailsInformant.config.browser_require_user = true

    blobs.each { assert_nil RailsInformant::BrowserContext.verify(it) }
  end

  test "with browser_require_user on, a blank user field the host filters still counts as no user" do
    RailsInformant.config.browser_require_user = true

    assert_nil generate(user_context: { secret: nil })
  end

  test "with browser_require_user on, a user whose only field the host filters verifies" do
    RailsInformant.config.browser_require_user = true

    assert_equal({ "secret" => "[FILTERED]" }, RailsInformant::BrowserContext.verify(generate(user_context: { secret: 7 })).user_context)
  end

  test "with browser_require_user on, a context rendered for a filtered blank user does not verify" do
    blob = generate(user_context: { secret: nil })
    RailsInformant.config.browser_require_user = true

    assert_nil RailsInformant::BrowserContext.verify(blob)
  end

  test "with browser_require_user on, a context for a user rendered over 24 hours ago does not verify" do
    RailsInformant.config.browser_require_user = true
    blob = travel_to(25.hours.ago) { generate }

    assert_nil RailsInformant::BrowserContext.verify(blob)
  end

  test "the blob does not expose the user in readable form" do
    decoded = generate.split("--").map { Base64.strict_decode64(it) }.join

    assert_not_includes decoded, "jane@example.com"
    assert_not_includes decoded, "\"id\":7"
  end

  private

  def generate(user_context: { class: "User", email: "jane@example.com", id: 7 })
    RailsInformant::Current.user_context = user_context
    RailsInformant::BrowserContext.generate ActionDispatch::TestRequest.create("action_dispatch.request_id" => "req-render")
  ensure
    RailsInformant::Current.user_context = nil
  end
end
