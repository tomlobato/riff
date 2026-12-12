# frozen_string_literal: true

require "singleton"

module Riff
  class Conf
    include Singleton

    SELECT_ALL = Sequel.lit('*').freeze

    # Default de path_id_check: só inteiro positivo em dígitos (sem zero à esquerda). O app sobrescreve.
    PATH_ID_CHECK = ->(context) { context.id.to_s.match?(/\A[1-9]\d*\z/) }

    KEYS = {
      custom_context_class: nil,
      db: nil,
      default_auth_clause: nil,
      default_auth_fields: SELECT_ALL,
      custom_auth_method: nil,
      default_auth_user_class: nil,
      default_content_type: "application/json",
      default_display_error_msg: "Error processing request",
      default_error_icon: nil,
      default_paginate: true,
      default_per_page: 20,
      default_response_icons: nil,
      error_reporter: nil,
      error_translator: nil,
      field_username: :username,
      logger: lambda { Logger.new(STDOUT) },
      max_per_page: 200,
      no_colon_mode: :id_if_digits_or_uuid,
      oas_root: nil,
      on_user: nil,
      param_username: :username,
      param_password: :password,
      path_id_check: lambda { PATH_ID_CHECK },
      resource_remap: {},
      resources_base_module: lambda { Resources },
      show_error_detail: false,
      strict_request_filters: false,
      filter_exposed_only: false,
      allow_excess_params_on_fallback: false,
      access_token_ttl: 60,
      refresh_token_ttl: 3600 * 24 * 90,
      # Seconds after a rotation in which the previous refresh token still gets the session's current
      # tokens (concurrent refreshes from one client); after that, presenting it revokes the session.
      refresh_reuse_grace: 30,
      token_class: nil,
      test_request_log_path: nil,
      user_fields: SELECT_ALL,
      user_login_payload_class: nil,
      user_token_fields: SELECT_ALL,
      validate_credentials_methods: lambda { Riff::Auth::DefaultMethod::Token::ValidateCredentials },
    }.freeze

    def self.configure(options = {})
      options.each { |key, val| instance.public_send(:"#{key}=", val) }
    end

    def self.set(key, val)
      instance.public_send(:"#{key}=", val)
    end

    # Brings a key (or every key, without an argument) back to its default. An explicit `nil` or
    # `false` set is a value like any other, so this is the way back to the default.
    def self.reset!(key = nil)
      instance.reset!(key)
    end

    def reset!(key = nil)
      keys = key ? [key.to_sym] : KEYS.keys
      keys.each do |k|
        raise(ArgumentError, "unknown Riff::Conf key: #{k}") unless KEYS.key?(k)

        ivar = :"@#{k}"
        remove_instance_variable(ivar) if instance_variable_defined?(ivar)
      end
      nil
    end

    KEYS.each do |key, val|
      class_eval <<-ACCESSORS, __FILE__, __LINE__ + 1
        def #{key}
          instance_variable_defined?(:@#{key}) ? @#{key} : default_value(:#{key})
        end

        def #{key}=(val)
          @#{key} = normalize_value(:#{key}, val)
        end

        def self.#{key}
          instance.#{key}
        end

        def self.#{key}=(val)
          instance.#{key} = val
        end
      ACCESSORS
    end

    private

    # A `false` default answers `false` (not `nil`); a lambda default is called once and memoized.
    def default_value(key)
      valuer = KEYS[key]
      return valuer unless valuer.is_a?(Proc)

      result = valuer.call
      instance_variable_set(:"@#{key}", result)
      result
    end

    def normalize_value(key, val)
      case key
      when :default_response_icons
        val&.transform_keys(&:to_sym)
      else
        val
      end
    end
  end
end
