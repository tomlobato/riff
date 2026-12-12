# frozen_string_literal: true

module Riff
  module Auth
    module DefaultMethod
      class SigninAuth < SigninAuthMethod
        # Only Strings: an array username would become `IN (...)` in the where and dodge the
        # per-username throttle by changing the key on every request.
        def request_is_authenticable?
          param_username.is_a?(String) && param_password.is_a?(String) &&
            param_username.present? && param_password.present?
        end

        def authenticate
          user = find_user
          compare_with_nobody unless user
          raise(Exceptions::InvalidCredentials) unless user&.authenticate(param_password)

          Conf.on_user&.new(user, :sign_in)&.call if user
          user
        end

        private

        # Unknown username: the user class may run a dummy password comparison, so the response time
        # does not reveal which usernames exist.
        def compare_with_nobody
          klass = Conf.default_auth_user_class
          klass.dummy_authenticate(param_password) if klass.respond_to?(:dummy_authenticate)
        end

        def find_user
          Conf.default_auth_user_class
              .where(Conf.field_username.to_sym => param_username)
              .where(Conf.default_auth_clause.to_h)
              .select(*Conf.default_auth_fields)
              .first
        end

        def param_username
          params[Conf.param_username.to_s]
        end

        def param_password
          params[Conf.param_password.to_s]
        end
      end
    end
  end
end
