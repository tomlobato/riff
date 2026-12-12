# frozen_string_literal: true

module Riff
  module ErrorHandler
    module_function

    # Conf.error_translator (callable error -> error) maps an app error to a RiffError, which is
    # then answered and (not) reported exactly like that RiffError. Applied wherever Riff first
    # rescues an error (RequestHandlers::Action and here); a RiffError passes through.
    def translate(error)
      Conf.error_translator&.call(error) || error
    end

    # Extra response headers of an error (only ServiceUnavailable carries them).
    def headers(error)
      error.respond_to?(:headers) ? error.headers.to_h.dup : {}
    end

    def handle(error)
      error = translate(error)
      unless error.is_a?(Riff::Exceptions::RiffError)
        Util.log_error(error)
        Conf.error_reporter&.call(error)
      end
      if riff_5xx?(error)
        Util.log_error(error)
        Conf.error_reporter&.call(error)
      end
      HandleError.new(error).call
    end

    # A Riff 5xx (a DomainError::Failed, for instance) is a failure that is not the user's: it is
    # logged and reported (its technical message leaves the response in production). A
    # RescuedActionError was already logged and reported, with the original error, by
    # RequestHandlers::Action.
    def riff_5xx?(error)
      error.is_a?(Riff::Exceptions::RiffError) && error.class::WEB_STATUS >= 500 &&
        !error.is_a?(Riff::Exceptions::RescuedActionError) && !error.is_a?(Riff::Exceptions::ServiceUnavailable)
    end
  end
end
