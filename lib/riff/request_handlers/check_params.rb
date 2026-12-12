# frozen_string_literal: true

require "concurrent/map"

module Riff
  module RequestHandlers
    class CheckParams < Base
      # Validator classes whose passthrough was already warned in this process (see #warn_passthrough).
      # A Concurrent::Map, not a Concurrent::Set: on Ruby 4 the `set` gem of the bundle (1.0.3) redefines
      # the core Set in Ruby when it loads, and a Set built before that has no @hash (`clear` breaks).
      PASSTHROUGH_WARNED = Concurrent::Map.new
      private_constant :PASSTHROUGH_WARNED

      # For specs: the set is per process, so an example that checks the warn starts it empty.
      def self.reset_passthrough_warnings!
        PASSTHROUGH_WARNED.clear
      end

      private

      def setup
        @action_validator = action_validator
      end

      def action_validator
        @context.action.camelize.to_sym
      end

      def class_nodes
        [Conf.resources_base_module, module_name, :Validators, @action_validator]
      end

      def run
        return unless @action_validator

        validator = Validate.new(
          class_nodes,
          @context.raw_params,
          allow_empty_params: allow_empty_params,
          context: @context
        )
        result = validator.call
        if result
          if fallback_passthrough?(validator)
            warn_passthrough
            @context.params = @context.raw_params.merge(result)
          else
            check_excess_params!(result)
            @context.params = result
          end
        end
        nil
      end

      def allow_empty_params
        @context.action != "update"
      end

      def check_excess_params!(result)
        excess_params = @context.raw_params.keys - result.keys
        raise(Riff::Exceptions::InvalidParameters, { excess_params: excess_params }.to_json) unless excess_params.empty?
      end

      def fallback_passthrough?(validator)
        Conf.allow_excess_params_on_fallback && validator.used_fallback
      end

      # Only when something actually goes through unvalidated (a request without params has nothing to
      # warn), and once per validator class per process: on the public API the passthrough is the normal
      # path of every index filter, so a line per request would be noise.
      def warn_passthrough
        return if @context.raw_params.empty?

        key = class_nodes.join("::")
        return unless PASSTHROUGH_WARNED.put_if_absent(key, true).nil?

        Conf.logger.warn(
          "[riff] no #{key}: params pass through unvalidated " \
          "(resource=#{@context.resource} action=#{@context.action}); logged once per process"
        )
      end
    end
  end
end
