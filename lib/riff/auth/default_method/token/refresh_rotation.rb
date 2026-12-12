# frozen_string_literal: true

module Riff
  module Auth
    module DefaultMethod
      module Token
        # Resolves the user of a refresh and rotates the session token.
        #
        # - Current token: rotate (compare-and-swap). Losing the swap means a concurrent refresh rotated it
        #   first, and that one is handled like the next case.
        # - Token of this session rotated away less than Conf.refresh_reuse_grace seconds ago: no rotation;
        #   the caller issues tokens for the session's current auth token (two refreshes from one client
        #   both keep the session).
        # - Rotated away before that: reuse. The session is revoked and the event reported.
        # The session row comes from token_id, signed in the JWT; a token minted without it only gets the
        # first case.
        class RefreshRotation
          def initialize(authorization_token)
            @validator = TokenValidator.new(authorization_token, :refresh_token)
          end

          def user
            @user ||= @validator.user_or_nil || grace_user || reuse!
          end

          # After Conf.on_user accepted #user: rotates unless #user came from the grace window.
          def rotate!
            return if @grace || UpdateAuthToken.new(user).call

            @user = grace_user || reuse!
          end

          private

          def message
            @validator.message
          end

          def grace_user
            row = session_row
            return unless row && row.updated_at && row.updated_at >= Time.now - Conf.refresh_reuse_grace

            @grace = true
            TokenValidator.new(nil, :refresh_token, message: message.merge(auth_token: row.authentication_token))
              .user_or_nil
          end

          def reuse!
            row = session_row
            if row
              Conf.token_class.where(id: row.id, invalidated_at: nil).update(invalidated_at: Time.now)
              Conf.error_reporter&.call(
                Exceptions::RefreshTokenReused.new("refresh token reused: token_id=#{row.id} user_id=#{row.user_id}")
              )
              raise(Exceptions::RefreshTokenReused)
            end
            raise(Exceptions::AuthFailure)
          end

          # The session the presented token was minted for, when it is still open and is not on that token
          # any more.
          def session_row
            id = message && message[:token_id]
            return unless id

            row = Conf.token_class.where(id: id).select(*Conf.user_token_fields).first
            return unless row && row.user_id == message[:user_id] && row.invalidated_at.nil?
            return if row.authentication_token == message[:auth_token]

            row
          end
        end
      end
    end
  end
end
