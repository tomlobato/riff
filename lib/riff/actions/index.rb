# frozen_string_literal: true

module Riff
  module Actions
    class Index < Base
      def call
        rows = body
        Request::Result.new({ data: rows, meta: pagination_meta(rows) }.compact)
      end

      private

      # Leadfy: toda lista paginada leva { page, per_page, total, total_pages } no
      # `meta` (antes cada endpoint decidia e o FE adivinhava). Sem `_limit`, sem
      # meta. Primeira página incompleta = total conhecido, sem COUNT.
      # Quem monta `body` fora do `query` deve sobrescrever com nil.
      def pagination_meta(rows)
        offset, limit = pagination
        return nil unless limit

        offset ||= 0
        total = offset.zero? && rows.size < limit ? rows.size : query.unlimited.unordered.count
        { page: (offset / limit) + 1, per_page: limit, total: total, total_pages: (total + limit - 1) / limit }
      end

      def body
        query.map { |rec| rec.values.merge(extra_fields(rec).to_h) }
      end

      def query
        q = model_class.select(*select)
        q = q.join(*join) if join
        offset, limit = pagination
        q = q.offset(offset).limit(limit).order(*order)
        apply_filters(q)
      end

      def join
        # may override — e.g. [:other_table, { foreign_key: :id }]
      end

      def default_filters
        [
          checked_request_filters,
          enforced_filters,
          extra_filters
        ].reject(&:blank?)
      end

      def apply_filters(q_result)
        hash_filters = {}
        clauses = []
        default_filters.flatten.compact.each do |filter|
          case filter
          when Hash
            # Chave repetida não sobrescreve: o escopo enforced não pode apagar o filtro do request,
            # e o request não pode apagar o escopo. O par que colide vira cláusula própria (AND).
            filter.each do |k, v|
              if hash_filters.key?(k)
                clauses << { k => v }
              else
                hash_filters[k] = v
              end
            end
          when Sequel::LiteralString, Sequel::SQL::PlaceholderLiteralString
            clauses << filter
          when String
            clauses << Sequel.lit(filter)
          else
            raise "Invalid filter type: #{filter.class}. It must be a hash, a Sequel literal or a valid Sequel literal string."
          end
        end
        clauses.unshift(hash_filters) unless hash_filters.empty?
        clauses.each { |f| q_result = q_result.where(f) }
        q_result
      end

      def enforced_filters
        scope
      end

      # Conf.strict_request_filters: a request filter that is not a column of the model is a 422
      # (I18n `unknown_param`), not an SQL "Unknown column". Checked after #request_filters, so
      # an action that strips its own params (e.g. a LIKE filter) keeps working.
      def checked_request_filters
        filters = request_filters
        reject_unknown_request_filters!(filters)
        filters
      end

      # The check of #checked_request_filters without applying anything: for an action that builds
      # its own #query (skipping #apply_filters) and still must refuse an unknown param.
      def reject_unknown_request_filters!(filters = request_filters)
        return unless Conf.strict_request_filters

        reject_nested_filter_values!(filters) if Conf.filter_exposed_only
        unknown = filters.keys.map { |key| filter_column(key) } - filterable_columns
        return if unknown.empty?

        msg = I18n.t("unknown_param", name: unknown.first)
        Exceptions::InvalidParameters.raise!(msg, display_msg: msg, field_errors: { unknown.first => [msg] })
      end

      # Leadfy: com Conf.filter_exposed_only (a API pública), filtro e ordenação só pelas colunas que
      # a resposta expõe (index_fields) e pelas que o recurso liberar (#filter_allow_extra_fields).
      # Coluna fora da resposta (senha, token, segredo) vira oráculo: o valor se acerta pela presença
      # da linha. Sem a flag, qualquer coluna da tabela (o comportamento de antes).
      def filterable_columns
        return model_class.columns unless Conf.filter_exposed_only

        (exposed_columns + filter_allow_extra_fields.to_a.map(&:to_sym)).uniq
      end

      # `status[password]=x` chega como { status: { password: 'x' } }, e o Sequel faz do Hash uma
      # expressão (`status = (password = 'x')`): a coluna escondida voltaria como oráculo pela porta
      # de uma exposta. Valor de filtro é escalar ou lista de escalares.
      def reject_nested_filter_values!(filters)
        nested = filters.find { |_, value| value.is_a?(Hash) || (value.is_a?(Array) && value.any? { |v| v.is_a?(Hash) || v.is_a?(Array) }) }
        return unless nested

        key = filter_column(nested.first)
        msg = "#{key}: valor de filtro tem de ser um valor ou uma lista de valores"
        Exceptions::InvalidParameters.raise!(msg, display_msg: msg, field_errors: { key => [msg] })
      end

      def exposed_columns
        Array(select).filter_map do |field|
          case field
          when Symbol then field
          when Sequel::SQL::AliasedExpression then field.alias.to_sym
          when Sequel::SQL::QualifiedIdentifier then field.column.to_sym
          end
        end
      end

      def filter_allow_extra_fields
        # may implement: colunas fora da resposta que ainda servem de filtro e de ordem
      end

      # A key may come qualified by an override (Sequel[:table][:col]): the column is what counts.
      def filter_column(key)
        (key.respond_to?(:column) ? key.column : key).to_sym
      end

      def request_filters
        raw = @context.params.reject { |k, _| k.to_s.index("_") == 0 }
        coerce_bool_filters(raw)
      end

      def coerce_bool_filters(hash)
        schema = model_class.respond_to?(:db_schema) ? model_class.db_schema : {}
        hash.each_with_object({}) do |(k, v), out|
          col = schema[k.to_sym] || schema[k.to_s.to_sym]
          if col && col[:type] == :boolean && v.is_a?(String)
            out[k] = case v.downcase
                     when 'true', '1'  then true
                     when 'false', '0' then false
                     else v
                     end
          else
            out[k] = v
          end
        end
      end

      def extra_filters
        # may implement
      end

      def extra_fields(_rec)
        # may implement
      end

      def pagination
        Helpers::Pagination.new(@context.params, paginate_settings).offset_limit
      end

      def paginate_settings
        { paginate: paginate?, per_page: per_page }
      end

      def paginate?
        paginate = Conf.default_paginate
        paginate.nil? || paginate
      end

      def per_page
        Conf.default_per_page
      end

      def default_order
        # May implement
      end

      def order
        Helpers::Order.new(
          @context.params[:_order].presence || default_order,
          @context.model_class,
          allow_extra_fields: (order_allow_extra_fields.to_a << default_order).compact,
          columns: filterable_columns
        ).order
      end

      def order_allow_extra_fields
        # may implement
      end

      def select
        settings.index_fields || model_class.columns
      end
    end
  end
end
