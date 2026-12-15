# KnownUser.V3.RubyOnRails
Before getting started please read the [documentation](https://github.com/queueit/Documentation/tree/main/serverside-connectors) to get acquainted with server-side connectors.

This connector supports Ruby v.3.0+ and Rails v.6.1+ (the first Rails version that supports Ruby 3.0). The gem itself has no Rails dependency: `RailsHttpContext` reads from the Rails request you pass in.

## Installation
Queue-it KnownUser V3 is distributed as a gem, which is how it should be used in your app.

Include the gem in your Gemfile:

```ruby
gem "queueit_knownuserv3"
```

You can find the latest released version [here](https://github.com/queueit/KnownUser.V3.RubyOnRails/releases/latest) and distributed 
gem [here](https://rubygems.org/gems/queueit_knownuserv3).


## Upgrading from 3.7.1
Version 3.8.0 changes how the HTTP context is passed to the connector. Code written for 3.7.1 or 3.6.x does not work unchanged. 3.8.1 has the same API as 3.8.0 and is the version to move to: it stops with a clear `NotImplementedError` when the provider wraps something that is not an `IHttpContext` (for example `QueueIt::HttpContextProvider.new(request)` with the raw Rails request), and it no longer prints a `cgi` warning on Ruby 4.0.

**Why upgrade from 3.7.1.** 3.7.1 keeps the HTTP context in one class variable that all threads share, so on a multi-threaded server (for example Puma) a request can be validated against the cookies and headers of another request. It also stops with a `NoMethodError` on a token such as `?queueittoken[]=x`, which a `rescue StandardError` swallows, so that visitor skips the waiting room. 3.8.0 passes the context per request, treats such a token as missing and sends the visitor to the queue, URL-encodes the token in the error redirect, and loads on Ruby 3.4 and newer under Bundler (3.7.1 requires `base64`, which is no longer a default gem in Ruby 3.4, so under Bundler it loads only if `base64` is in your `Gemfile.lock`). If you can, move to 3.8.1 rather than staying on 3.7.1.

**Already on 3.7.2 from GitHub?** The 3.7.2 release on GitHub (it was never published to rubygems.org) already has this API, and 3.8.0 uses the same one. You do not need to change any code (unless it calls one of the helper methods listed below), but you should move to 3.8.1: 3.7.2 has a bug where an expired queue cookie plus a valid queue token cancels the cookie that was just stored, so the visitor is sent back through the queue. 3.8.0 and later fix it. Because 3.7.2 was only on GitHub, a Gemfile that pins the 3.7.2 tag or a commit (`tag:` or `ref:`), or a vendored copy of the code, does not move on `bundle update`. One that tracks the GitHub master branch does move, but it still installs from git and not from the published gem. Switch it to the published gem:

```ruby
gem "queueit_knownuserv3", "~> 3.8.1"
```

**An app that is not migrated fails on every request.** Code written for 3.7.1 calls `setHttpContext`, which now raises `NotImplementedError`. Code written for 3.6.x passes the Rails `request` where the provider now goes, and the three methods whose argument count did not change (`validateRequestByIntegrationConfig`, `resolveQueueRequestByLocalConfig` and `cancelRequestByLocalConfig`) raise `NotImplementedError` for that as well (`extendQueueCookie` has a different argument count and raises `ArgumentError`, see below). A `rescue StandardError` does not catch it, on purpose, so that nobody carries on without the waiting room by accident. Every request that runs the connector therefore fails (in a Rails app, with a 500 error page) until the code is changed. This is an outage, not a logged error, so treat the move to 3.8 as a code change that you test before you deploy, not as a routine `bundle update`.

**Do not let Bundler move you to 3.8 by accident.** A Gemfile line without a version (`gem "queueit_knownuserv3"`), or with `"~> 3.7"` or `"~> 3.6"`, installs 3.8.1 on the next `bundle update`, and so does an automated version bump (Dependabot, Renovate). Your calls then fail (see the paragraph above). Pin the version you run today until you have migrated, for example `"3.7.1"` or `"3.6.1"`. Any constraint that excludes 3.8 holds you back, but one that allows a newer version than the one you run moves you to it: `"~> 3.7.1"` is only right if you are on 3.7.1 already, and it would move a 3.6.x app to 3.7.1.

```ruby
# Example only: use the version you run today (see Gemfile.lock), not necessarily 3.7.1
gem "queueit_knownuserv3", "3.7.1"
```

**Check what a failure does in your integration.** The sample app calls the connector inside `rescue StandardError` and only logs the error. If your integration does the same, any `StandardError` from the connector (for example an `ArgumentError`, or an error in your own code around the call) lets every request through without the waiting room, and nothing looks broken. The migration errors above are `NotImplementedError`, which that rescue does not catch, so they stop the request. Log the exception at error level in that `rescue` and alert on it, so that a failure is noticed on the first request and not by a missing queue.

- `QueueIt::SDKInitializer.setHttpContext`, `QueueIt::HttpContextProvider.setHttpContext` and the class method `QueueIt::HttpContextProvider.httpContext` are removed. Nothing is stored globally any more. Calling any of them raises `NotImplementedError` with a link to this section, and the request fails until you remove the call.
- Create a `QueueIt::HttpContextProvider` for each request and pass it as the **last argument** to `validateRequestByIntegrationConfig`, `resolveQueueRequestByLocalConfig`, `cancelRequestByLocalConfig` and `extendQueueCookie`. If one of them gets something that is not a provider, such as the Rails `request` that 3.6.x passed, it raises `NotImplementedError` with a link to this section.
- If the provider wraps something that is not a `QueueIt::IHttpContext`, such as `QueueIt::HttpContextProvider.new(request)` with the raw Rails request instead of `QueueIt::RailsHttpContext.new(request)`, the same methods raise `NotImplementedError` too (3.8.1 and newer).
- Four `QueueIt::KnownUser` class methods that were public in 3.7.1 are private since 3.8.0. Calling one raises `NoMethodError`, which is a `StandardError`, so a `rescue StandardError` swallows it. Search your code for these names before you upgrade:
  - `getRealOriginalUrl` (3.7.1 took no arguments): use `httpContextProvider.httpContext.url`. It is the same value, because `getRealOriginalUrl` returned the `url` of the HTTP context.
  - `getRuntime`: use `RUBY_VERSION`.
  - `handleQueueAction` and `handleCancelAction`: internal, with no replacement. `validateRequestByIntegrationConfig` calls them for you, so use the four entry points instead: `validateRequestByIntegrationConfig`, `resolveQueueRequestByLocalConfig`, `cancelRequestByLocalConfig` and `extendQueueCookie`. Their argument list also changed in 3.8.0.
- Read the queue token with `QueueIt::Utils::getParameterByName(requestUrl, QueueIt::KnownUser::QUEUEIT_TOKEN_KEY)`. This replaces a `request.query_parameters[QueueIt::KnownUser::QUEUEIT_TOKEN_KEY.to_sym]` lookup. It is recommended, not required: for `?queueittoken[]=123` that lookup returns an Array, which 3.7.1 could not handle (see "Why upgrade" above) and 3.8.0 treats as a missing token, while `getParameterByName` always returns a String, or `nil` when the parameter is not a plain `queueittoken=...` one.
- 3.7.2 (GitHub only) also had these helpers as public methods: `getUserInQueueService`, `isQueueAjaxCall`, `generateTargetUrl`, `convertToInt`, `logMoreRequestDetails`, `setDebugCookie`, `_resolveQueueRequestByLocalConfig` and `_cancelRequestByLocalConfig`, because a `private` keyword does not apply to `def self.` methods. 3.7.1 and 3.8.0 and later have them private. If your code was written against 3.7.2 and calls one, it must stop doing so.
- Ruby 3.0 or newer is required (`required_ruby_version`). On a Ruby older than 3.0, Bundler cannot install 3.8.x and resolves to an older version (3.7.1 at most).
- The gem now ships only `lib/`, `LICENSE` and `README.md`, and its license metadata is `MIT` (3.7.1 declared `LGPL-3.0` in its metadata but already shipped the MIT `LICENSE`; 3.6.x shipped the LGPL-3.0 text, and older versions shipped no license file).

Before (3.7.1):

```ruby
QueueIt::HttpContextProvider::setHttpContext(QueueIt::RailsHttpContext.new(request))

validationResult = QueueIt::KnownUser.validateRequestByIntegrationConfig(
  requestUrlWithoutToken, queueitToken, configJson, customerId, secretKey)
```

After (3.8.0):

```ruby
httpContextProvider = QueueIt::HttpContextProvider.new(QueueIt::RailsHttpContext.new(request))

validationResult = QueueIt::KnownUser.validateRequestByIntegrationConfig(
  requestUrlWithoutToken, queueitToken, configJson, customerId, secretKey, httpContextProvider)
```

If you use a custom `IHttpContext` subclass, pass an instance of it to `QueueIt::HttpContextProvider.new` the same way.

### Upgrading from 3.6.x and older

3.3 to 3.6.x passed the Rails `request` as the last argument. Replace it with the provider the same way as above, so `..., secretKey, request)` becomes `..., secretKey, QueueIt::HttpContextProvider.new(QueueIt::RailsHttpContext.new(request)))`.

`extendQueueCookie` also changed its argument list:

```ruby
# 3.6.x
QueueIt::KnownUser.extendQueueCookie(eventId, cookieValidityMinute, cookieDomain, secretKey, request)

# 3.8.0
QueueIt::KnownUser.extendQueueCookie(eventId, cookieValidityMinute, cookieDomain, isCookieHttpOnly, isCookieSecure, secretKey, httpContextProvider)
```

A 3.6.x call to `extendQueueCookie` has 5 arguments and raises `ArgumentError`, which is a `StandardError`, so a `rescue StandardError` around that call catches it. The other three methods take the same number of arguments as before, so a call that still passes `request` is accepted by Ruby. The method then sees that the last argument is not a provider and raises `NotImplementedError` with a link to this section. As for 3.7.1 code, that is an outage until the call is changed, and a `rescue StandardError` does not catch it.

3.2.x also passed the cookie jar (`..., secretKey, cookieJar, request)`), so its calls have one argument more than 3.8.0 and raise `ArgumentError`, which a `rescue StandardError` catches and lets the request through without the waiting room. If you are on 3.2.x, migrate before you upgrade.

## Implementation
If we have the `integrationconfig.json` copied in the rails app folder then 
the following example of a controller is all that is needed to validate that a user has been through the queue:

```ruby
class ResourceController < ApplicationController
  def index
    begin

      configJson = File.read('integrationconfig.json')
      customerId = "" # Your Queue-it customer ID
      secretKey = "" # Your 72 char secret key as specified in Go Queue-it self-service platform

      requestUrl = request.original_url
      pattern = Regexp.new("([\\?&])(" + QueueIt::KnownUser::QUEUEIT_TOKEN_KEY + "=[^&]*)", Regexp::IGNORECASE)
      requestUrlWithoutToken = requestUrl.gsub(pattern, '')
      # The requestUrlWithoutToken is used to match Triggers and as the Target url (where to return the users to).
      # It is therefor important that this is exactly the url of the users browsers. So, if your webserver is 
      # behind e.g. a load balancer that modifies the host name or port, reformat requestUrlWithoutToken before proceeding.		
      # Example of replacing host from requestUrlWithoutToken  
      #requestUriNoToken = URI.parse(requestUrlWithoutToken)
      #requestUriNoToken.host = "INSERT-REPLACEMENT-HOST-HERE"
      #requestUrlWithoutToken = requestUriNoToken.to_s

      queueitToken = QueueIt::Utils::getParameterByName(requestUrl, QueueIt::KnownUser::QUEUEIT_TOKEN_KEY)

      httpContextProvider = QueueIt::HttpContextProvider.new(QueueIt::RailsHttpContext.new(request))

      # Verify if the user has been through the queue
      validationResult = QueueIt::KnownUser.validateRequestByIntegrationConfig(
        requestUrlWithoutToken,
        queueitToken,
        configJson,
        customerId,
        secretKey,
				httpContextProvider)

      if(validationResult.doRedirect)      
        #Adding no cache headers to prevent browsers to cache requests
        response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate, max-age=0"
        response.headers["Pragma"] = "no-cache"
        response.headers["Expires"] = "Fri, 01 Jan 1990 00:00:00 GMT"
        #end

        if(!validationResult.isAjaxResult)
          # Send the user to the queue - either becuase hash was missing or becuase is was invalid
          redirect_to validationResult.redirectUrl
          return
        else
          ajaxQueueRedirectHeaderName = validationResult.getAjaxQueueRedirectHeaderKey()
          response.headers[ajaxQueueRedirectHeaderName] = validationResult.getAjaxRedirectUrl()
          response.headers["Access-Control-Expose-Headers"] = ajaxQueueRedirectHeaderName
          head :ok
          return
        end       
      else
        # Request can continue, we remove queueittoken from url to avoid sharing of user specific token	
        if(requestUrl != requestUrlWithoutToken && validationResult.actionType == "Queue")	
          redirect_to requestUrlWithoutToken
          return
        end
      end
    rescue StandardError => stdErr
      # There was an error validating the request.
      # This rescue fails open: the request continues without the waiting room. Log the error at error level
      # (use your own logging framework if you do not use Rails.logger) and alert on it, so that a broken
      # integration or a bad upgrade does not go unnoticed.
      Rails.logger.error("Queue-it validation failed, the request continues without the queue: #{stdErr.class}: #{stdErr.message}")
    end
  end
end
```


## Implementation using inline queue configuration
Specify the configuration in code without using the Trigger/Action paradigm. In this case it is important *only to queue-up page requests* and not requests for resources. 
This can be done by adding custom filtering logic before caling the `QueueIt::KnownUser.resolveQueueRequestByLocalConfig` method. 

The following is an example of how to specify the configuration in code:

```ruby
class ResourceController < ApplicationController	
  def index	
    begin 	  

      customerId = "" # Your Queue-it customer ID
      secretKey = "" # Your 72 char secret key as specified in Go Queue-it self-service platform		
      eventConfig = QueueIt::QueueEventConfig.new
      eventConfig.eventId = "" # ID of the queue to use
      eventConfig.queueDomain = "xxx.queue-it.net" # Domain name of the queue.
      # eventConfig.cookieDomain = ".my-shop.com" # Optional - Domain name where the Queue-it session cookie should be saved
      eventConfig.cookieValidityMinute = 15 # Validity of the Queue-it session cookie should be positive number.
      eventConfig.extendCookieValidity = true # Should the Queue-it session cookie validity time be extended each time the validation runs?
      # eventConfig.culture = "da-DK" # Optional - Culture of the queue layout in the format specified here: https:#msdn.microsoft.com/en-us/library/ee825488(v=cs.20).aspx. If unspecified then settings from Event will be used.
      # eventConfig.layoutName = "NameOfYourCustomLayout" # Optional - Name of the queue layout. If unspecified then settings from Event will be used.

      requestUrl = request.original_url
      queueitToken = QueueIt::Utils::getParameterByName(requestUrl, QueueIt::KnownUser::QUEUEIT_TOKEN_KEY)

      httpContextProvider = QueueIt::HttpContextProvider.new(QueueIt::RailsHttpContext.new(request))

      # Verify if the user has been through the queue
      validationResult = QueueIt::KnownUser.resolveQueueRequestByLocalConfig(
        requestUrl,
        queueitToken,
        eventConfig,
        customerId,
        secretKey,
        httpContextProvider)

      if(validationResult.doRedirect)	
        #Adding no cache headers to prevent browsers to cache requests
        response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate, max-age=0"
        response.headers["Pragma"] = "no-cache"
        response.headers["Expires"] = "Fri, 01 Jan 1990 00:00:00 GMT"
        #end
        if(!validationResult.isAjaxResult)
          # Send the user to the queue - either becuase hash was missing or becuase is was invalid
          redirect_to validationResult.redirectUrl
          return
        else
          ajaxQueueRedirectHeaderName = validationResult.getAjaxQueueRedirectHeaderKey()
          response.headers[ajaxQueueRedirectHeaderName] = validationResult.getAjaxRedirectUrl()
          response.headers["Access-Control-Expose-Headers"] = ajaxQueueRedirectHeaderName
          head :ok
          return
        end
      else
        # Request can continue - we remove queueittoken form querystring parameter to avoid sharing of user specific token				
        pattern = Regexp.new("([\\?&])(" + QueueIt::KnownUser::QUEUEIT_TOKEN_KEY + "=[^&]*)", Regexp::IGNORECASE)
        requestUrlWithoutToken = requestUrl.gsub(pattern, '')

        if(requestUrl != requestUrlWithoutToken && validationResult.actionType == "Queue")
          redirect_to requestUrlWithoutToken
          return
        end
      end
    rescue StandardError => stdErr
      # There was an error validating the request.
      # This rescue fails open: the request continues without the waiting room. Log the error at error level
      # (use your own logging framework if you do not use Rails.logger) and alert on it, so that a broken
      # integration or a bad upgrade does not go unnoticed.
      Rails.logger.error("Queue-it validation failed, the request continues without the queue: #{stdErr.class}: #{stdErr.message}")
    end
  end
end
```


## Advanced Features
### Request body trigger

The connector supports triggering on request body content. An example could be a POST call with specific item ID where you want end-users to queue up for.
For this to work, you will need to contact Queue-it support or enable request body triggers in your integration settings in your GO Queue-it platform account.
Once enabled you will need to update your integration so request body is available for the connector.  
You need to create a custom RailsHttpContext similar to this one (make sure to inherit from `QueueIt::RailsHttpContext`):

```ruby
class RailsHttpContextWithRequestBody < QueueIt::RailsHttpContext
  @request

  def initialize(request)
    super
    @request = request
  end

  def requestBodyAsString
    return @request.raw_post
  end
end
```

Then, on each request, before calling any of the SDK methods, create the `HttpContextProvider` with your custom context instead of `QueueIt::RailsHttpContext`, and pass it as the last argument to the SDK methods:

```ruby
httpContextProvider = QueueIt::HttpContextProvider.new(RailsHttpContextWithRequestBody.new(request))
```