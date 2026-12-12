# frozen_string_literal: true

module Riff
  module Auth
    module DefaultMethod
      module Token
        class CreateToken
          def initialize(user, type, expires_at)
            @user = user
            @type = type
            @expires_at = expires_at
            @user.user_token ||= create_user_token
          end

          def call
            JwtSigner.encode(data: message, expires_at: @expires_at, purpose: purpose)
          end

          private

          def message
            {
              user_id: @user.id,
              auth_token: @user.user_token.authentication_token,
              # Session row: lets the refresh tell a rotated-away token of this session (grace or reuse)
              # from an unknown one.
              token_id: @user.user_token.id,
              inpersonator_id: @user.inpersonator_id,
              **inpersonator_type_field
            }
          end

          # Tipo de quem impersona, quando o user tem: vai no JWT e na linha do token, para o refresh manter. Sem ele,
          # nem a chave entra (JWT e token class de quem não usa ficam como eram).
          def inpersonator_type_field
            type = @user.inpersonator_type if @user.respond_to?(:inpersonator_type)
            type ? { inpersonator_type: type } : {}
          end

          def purpose
            "#{@type}_token".to_sym
          end

          def create_user_token
            Conf.token_class.new(
              user_id: @user.id,
              inpersonator_id: @user.inpersonator_id,
              authentication_token: Util.generate_authentication_token,
              created_at: Time.now,
              **inpersonator_type_field
            ).save_without_log
          end
        end
      end
    end
  end
end
