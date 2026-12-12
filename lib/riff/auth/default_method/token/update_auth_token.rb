# frozen_string_literal: true

module Riff
  module Auth
    module DefaultMethod
      module Token
        # Rotates the session's authentication_token with a compare-and-swap: only the request that still
        # sees the token it validated wins. Returns false when another refresh rotated it first.
        class UpdateAuthToken
          def initialize(user)
            @user = user
          end

          def call
            token = @user.user_token
            new_token = Util.generate_authentication_token
            swapped = Conf.token_class
              .where(id: token.id, authentication_token: token.authentication_token, invalidated_at: nil)
              .update(authentication_token: new_token, updated_at: Time.now)
            return false unless swapped == 1

            token.values[:authentication_token] = new_token
            true
          end
        end
      end
    end
  end
end
