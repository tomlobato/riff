# frozen_string_literal: true

module Riff
  module Session
    class Refresh
      def initialize(headers)
        @headers = headers
      end

      def call
        # Same account checks as sign-in (e.g. disabled user or company): a session is only renewed for
        # an account that could still sign in.
        Conf.on_user&.new(rotation.user, :refresh)&.call
        rotation.rotate!
        Request::Result.new({ data: body })
      end

      private

      def rotation
        @rotation ||= Auth::DefaultMethod::Token::RefreshRotation.new(
          @headers["Authorization"]&.sub(/\ABearer /i, "")
        )
      end

      def body
        {
          tokens: ::Riff::Auth::DefaultMethod::Token::CreateTokens.new(rotation.user).call
        }
      end
    end
  end
end
