# frozen_string_literal: true

module Riff
  module RequestHandlers
    # Id de path fora do formato aceito (Conf.path_id_check): 404, antes da autorização.
    class PathId < Base
      private

      def run
        check = Conf.path_id_check
        return if check.nil? || @context.id.nil? || check.call(@context)

        raise(Exceptions::ResourceNotFound)
      end
    end
  end
end
