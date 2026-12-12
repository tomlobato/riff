# frozen_string_literal: true

module Riff
  module Request
    class Context
      module WebRequest
        def headers
          request.headers
        end

        def params=(par)
          @params = par
        end

        def params
          @params || raw_params
        end

        def raw_params
          @raw_params ||= request.params.deep_symbolize_keys
        end

        def path
          request.path
        end

        # IP do cliente pelo Rack: o X-Forwarded-For, do fim para o começo, sem os proxies de rede privada,
        # e o REMOTE_ADDR quando não há XFF. O antigo Riff::Request::RemoteIp lia `headers` do plugin
        # request_headers do Roda, que prefixa HTTP_ (HTTP_X_FORWARDED_FOR virava HTTP_HTTP_X_FORWARDED_FOR):
        # ignorava o XFF do ingress e aceitava um `Http-X-Forwarded-For` mandado pelo cliente.
        def remote_ip
          @remote_ip ||= request.ip
        end

        def request_method
          @request_method ||= Util.const_get(:Riff, :HttpVerbs, request.request_method.upcase.to_sym)
        end

        def url
          request.url
        end
      end
    end
  end
end
