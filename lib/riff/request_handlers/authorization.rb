# frozen_string_literal: true

module Riff
  module RequestHandlers
    class Authorization < Base
      private

      def setup
        @authorizer_class = authorize_class
      end

      def authorize_class
        Util.const_get(class_nodes, anchor: true)
      end

      def class_nodes
        [Conf.resources_base_module, module_name, :Authorize]
      end

      # The 403 detail of a Riff 4xx reaches any logged user, in production too: it never names a class.
      # The class goes to the log.
      def run
        unless @authorizer_class
          Conf.logger.warn("[riff] #{class_nodes.join("::")} not found: 403")
          raise_authorization_error!("authorization not implemented for this resource")
        end

        handle_result(check_permission)
      end

      def check_permission
        instance = @authorizer_class.new(@context, user)
        method = "#{@context.action}?".to_sym
        unless instance.respond_to?(method)
          Conf.logger.warn("[riff] #{method} not implemented in #{@authorizer_class}: 403")
          raise_authorization_error!("authorization not implemented for this action")
        end

        instance.__send__(method)
      end

      def handle_result(result)
        case result
        when true
          # allow
        when false, nil
          raise_authorization_error!
        when Hash
          @context.scope = result.symbolize_keys
          nil
        when Sequel::SQL::PlaceholderLiteralString, Sequel::LiteralString
          @context.scope = result
          nil
        else
          raise(invalid_authorization_result(result))
        end
      end

      def raise_authorization_error!(msg = nil)
        raise(Exceptions::AuthorizationFailure, msg)
      end

      def user
        @context.user
      end

      def invalid_authorization_result(result)
        msg = "Authorization result must be one of true, false, nil, Sequel.lit(...) or a hash. We've got a '#{result.class}'."
        Exceptions::InvalidAuthorizationResult.new(msg)
      end
    end
  end
end
