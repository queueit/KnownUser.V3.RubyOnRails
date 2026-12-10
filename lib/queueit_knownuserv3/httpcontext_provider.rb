module QueueIt
  class IHttpContext
    def userAgent
      raise 'userAgent not implemented'
    end

    def headers
      raise 'headers not implemented'
    end

    def url
      raise 'url not implemented'
    end

    def userHostAddress
      raise 'userHostAddress not implemented'
    end

    def cookieManager
      raise 'cookieManager not implemented'
    end

    def requestBodyAsString
      raise 'requestBodyAsString not implemented'
    end
  end

  class RailsHttpContext < IHttpContext
    def initialize(request)
      @request = request
    end

    def userAgent
      @request.user_agent
    end

    def headers
      @request.headers
    end

    def url
      @request.env["rack.url_scheme"] + "://" + @request.env["HTTP_HOST"] + @request.original_fullpath
    end

    def userHostAddress
      @request.remote_ip
    end

    def cookieManager
      CookieManager.new(@request.cookie_jar)
    end

    def requestBodyAsString
      ''
    end
  end


  # Both constants are private so that nothing but the two stubs below becomes public API of the gem.
  UPGRADE_NOTES_URL = "https://github.com/queueit/KnownUser.V3.RubyOnRails/tree/3.8.0#upgrading-from-371"
  private_constant :UPGRADE_NOTES_URL

  # SDKInitializer and HttpContextProvider.setHttpContext were removed in 3.8.0. They are kept as stubs only
  # so that code written for 3.7.1 stops with a clear message. NotImplementedError is not a StandardError,
  # so a `rescue StandardError` around the connector does not swallow it and let visitors past the waiting room.
  REMOVED_SET_HTTP_CONTEXT = lambda do |methodName|
    "#{methodName} was removed in queueit_knownuserv3 3.8.0. Create a " +
      "QueueIt::HttpContextProvider for each request and pass it as the last argument to every " +
      "QueueIt::KnownUser call. See #{UPGRADE_NOTES_URL}"
  end
  private_constant :REMOVED_SET_HTTP_CONTEXT

  class SDKInitializer
    def self.setHttpContext(*)
      raise NotImplementedError, REMOVED_SET_HTTP_CONTEXT.call("QueueIt::SDKInitializer.setHttpContext")
    end
  end

  class HttpContextProvider

		def initialize(httpContext, userInQueueService = nil)
			@httpContext = httpContext
			@userInQueueService = userInQueueService
		end

    def self.setHttpContext(*)
      raise NotImplementedError, REMOVED_SET_HTTP_CONTEXT.call("QueueIt::HttpContextProvider.setHttpContext")
    end

    # 3.7.1 also had this class method to read the global context.
    def self.httpContext(*)
      raise NotImplementedError, REMOVED_SET_HTTP_CONTEXT.call("QueueIt::HttpContextProvider.httpContext")
    end

    def httpContext
      @httpContext
    end

    def userInQueueService
      @userInQueueService
    end
  end
end