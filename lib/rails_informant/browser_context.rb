module RailsInformant
  # The render-time context a page echoes back in its reports. Encrypted, not
  # just signed, so user details stay unreadable in page HTML that third-party
  # scripts or cached copies can see.
  module BrowserContext
    IDENTITY_TTL = 24.hours
    PURPOSE = :browser_report

    class << self
      # Returns nil when the endpoint would refuse the context, so a page that
      # cannot report loads no client.
      def generate(request)
        user_context = ContextBuilder.build_user_context(request.env)
        return if RailsInformant.config.browser_require_user && !user?(user_context)

        encryptor.encrypt_and_sign({
          "rendered_at" => Time.current.iso8601(6),
          "request_id" => request.request_id,
          "revision" => RailsInformant.current_git_sha,
          "user_context" => user_context
        }, purpose: PURPOSE)
      end

      # Returns nil for a blob the endpoint must refuse. The message has no
      # expiry so a long-open tab still supplies its render time and revision,
      # which keep a stale page from reopening a fixed group; only the identity
      # parts age out. With browser_require_user on, a context whose identity
      # is absent or aged out is refused.
      def verify(blob)
        return unless blob.is_a?(String)

        payload = encryptor.decrypt_and_verify(blob, purpose: PURPOSE) or return
        rendered_at = Time.iso8601(payload["rendered_at"])
        fresh = rendered_at > IDENTITY_TTL.ago
        return if RailsInformant.config.browser_require_user && !(fresh && user?(payload["user_context"]))

        BrowserReport::Context.new(
          rendered_at:,
          request_id: (payload["request_id"] if fresh),
          revision: payload["revision"],
          user_context: (payload["user_context"] if fresh)
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage
        nil
      end

      private

      # A host may set an empty or all-nil user context on signed-out
      # requests, and ContextFilter passes such a hash through.
      def user?(user_context)
        user_context.present? && user_context.values.any?(&:present?)
      end

      # The serializer is explicit so the host's message_serializer default
      # cannot change the payload's shape or key types.
      def encryptor
        ActiveSupport::MessageEncryptor.new Rails.application.key_generator.generate_key("informant_browser", 32), serializer: :json
      end
    end
  end
end
