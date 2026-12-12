# frozen_string_literal: true

module Riff
  module Actions
    module Helpers
      class Pagination
        # Page size is `_limit` only. `_per_page` is refused out loud — a client
        # sending it must not get the default page size without noticing.
        REFUSED_PARAMS = %i[_per_page].freeze
        # Maior OFFSET aceito: acima disso o banco recusa o SQL e o pedido viraria 500.
        MAX_OFFSET = (2**63) - 1

        def initialize(params, settings)
          @params = params
          @settings = settings
          refuse_params!
          @page = page
          @limit = limit
          raise_invalid_pagination!(:_page) if offset && offset > MAX_OFFSET
        end

        def offset_limit
          [offset, @limit]
        end

        private

        def offset
          return unless @page && @limit

          (@page - 1) * @limit
        end

        def page
          value = read(:_page)
          return unless value

          raise_invalid_pagination!(:_page) if value < 1

          value
        end

        # An action that does not paginate returns every row: the default page
        # size applies only where pagination is on.
        def limit
          value = read(:_limit)
          return unless value || @settings[:paginate]

          raise_invalid_pagination!(:_limit) if value&.zero?

          [value || @settings[:per_page], Conf.max_per_page].compact.min
        end

        def read(key)
          value = @params[key].presence
          return unless value

          raise_invalid_pagination!(key) unless @settings[:paginate]
          # Na pública o param chega cru: `_page[]=1` é Array, `_limit[x]=1` é Hash (o `=~` dava 500).
          text = value.to_s unless value.is_a?(Enumerable)
          raise_invalid_pagination!(key) unless text&.match?(Constants::ONLY_DIGITS)

          Integer(text, 10)
        end

        def refuse_params!
          REFUSED_PARAMS.each { |key| raise_invalid_pagination!(key) if @params.key?(key) }
        end

        def raise_invalid_pagination!(key)
          Exceptions::InvalidParameters.raise!(field_errors: { key => @params[key] })
        end
      end
    end
  end
end
