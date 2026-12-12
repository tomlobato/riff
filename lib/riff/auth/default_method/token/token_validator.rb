# frozen_string_literal: true

module Riff
  module Auth
    module DefaultMethod
      module Token
        class TokenValidator
          attr_reader :message

          # message: an already decoded payload (the refresh grace re-validates one with the session's current
          # auth_token); without it, authorization_token is decoded for purpose.
          def initialize(authorization_token, purpose, message: nil)
            @message = message || decode(authorization_token, purpose)
          end

          def call
            user_or_nil || raise(Exceptions::AuthFailure)
          end

          def user_or_nil
            return unless valid?

            user.inpersonator_id = @message[:inpersonator_id] if @message[:inpersonator_id]
            user.inpersonator_type = @message[:inpersonator_type] if @message[:inpersonator_type] && user.respond_to?(:inpersonator_type=)
            user.user_token = user_token
            user
          end

          private

          def decode(authorization_token, purpose)
            JwtSigner.decode(message: authorization_token, purpose: purpose)
          end

          def valid?
            @message && user && user_token && user_token.user_id == user.id && user_token.invalidated_at.nil?
          end

          def user
            @user ||= user_class.where(id: @message[:user_id]).select(*Conf.user_fields).first
          end

          def user_class
            Conf.default_auth_user_class
          end

          def user_token
            @user_token ||= Conf.token_class.where(authentication_token: @message[:auth_token]).select(*Conf.user_token_fields).first
          end
        end
      end
    end
  end
end
