require 'test/unit'
require 'json'
require_relative '../../lib/queueit_knownuserv3'

module QueueIt
	class HttpContextMock < IHttpContext
		attr_accessor :userAgent
		attr_accessor :headers
		attr_accessor :url
		attr_accessor :userHostAddress
		attr_accessor :cookieManager
		attr_accessor :requestBodyAsString

		def initialize
			@headers = {}
		end
	end

	class UserInQueueServiceMock
		attr_reader :extendQueueCookieCalls
		attr_reader :validateQueueRequestCalls
		attr_reader :validateCancelRequestCalls
		attr_reader :getIgnoreActionResultCalls

		attr_accessor :validateQueueRequestResult
		attr_accessor :validateCancelRequestResult
		attr_accessor :getIgnoreActionResult
		attr_accessor :validateCancelRequestRaiseException
		attr_accessor :validateQueueRequestRaiseException

		def initialize
			@extendQueueCookieCalls = {}
			@validateQueueRequestCalls = {}
			@validateCancelRequestCalls = {}
			@getIgnoreActionResultCalls = {}
			@validateCancelRequestRaiseException = false
			@validateQueueRequestRaiseException = false
			@validateQueueRequestResult = RequestValidationResult.new(ActionTypes::QUEUE, nil, nil, nil, nil, nil)
			@validateCancelRequestResult = RequestValidationResult.new(ActionTypes::CANCEL, nil, nil, nil, nil, nil)
			@getIgnoreActionResult = RequestValidationResult.new(ActionTypes::IGNORE, nil, nil, nil, nil, nil)
		end

		def extendQueueCookie(eventId, cookieValidityMinute, cookieDomain, isCookieHttpOnly, isCookieSecure, secretKey)
			@extendQueueCookieCalls[@extendQueueCookieCalls.length] = {
				"eventId" => eventId,
				"cookieValidityMinute" => cookieValidityMinute,
				"cookieDomain" => cookieDomain,
				"isCookieHttpOnly" => isCookieHttpOnly,
				"isCookieSecure" => isCookieSecure,
				"secretKey" => secretKey
			}
		end

		def validateQueueRequest(targetUrl, queueitToken, config, customerId, secretKey)
			@validateQueueRequestCalls[@validateQueueRequestCalls.length] = {
				"targetUrl" => targetUrl,
				"queueitToken" => queueitToken,
				"config" => config,
				"customerId" => customerId,
				"secretKey" => secretKey
			}

			if(@validateQueueRequestRaiseException)
				raise Exception.new, "Exception"
			end

			return @validateQueueRequestResult
		end

		def validateCancelRequest(targetUrl, config, customerId, secretKey)
			@validateCancelRequestCalls[@validateQueueRequestCalls.length] = {
				"targetUrl" => targetUrl,
				"config" => config,
				"customerId" => customerId,
				"secretKey" => secretKey
			}

			if(@validateCancelRequestRaiseException)
				raise Exception.new, "Exception"
			end
			return @validateCancelRequestResult
		end

		def getIgnoreActionResult(actionName)
			@getIgnoreActionResultCalls[@getIgnoreActionResultCalls.length] = {"actionName" => actionName}
			return @getIgnoreActionResult
		end
	end

	class QueueITTokenGenerator
		def self.generateDebugToken(eventId, secretKey, expired)
			ts = (Time.now.getutc.tv_sec + 1000).to_s
			if(expired)
				ts = (Time.now.getutc.tv_sec - 1000).to_s
			end
			tokenWithoutHash = QueueUrlParams::EVENT_ID_KEY + QueueUrlParams::KEY_VALUE_SEPARATOR_CHAR + eventId +
				QueueUrlParams::KEY_VALUE_SEPARATOR_GROUP_CHAR +
				QueueUrlParams::REDIRECT_TYPE_KEY + QueueUrlParams::KEY_VALUE_SEPARATOR_CHAR + "debug" +
				QueueUrlParams::KEY_VALUE_SEPARATOR_GROUP_CHAR +
				QueueUrlParams::TIMESTAMP_KEY + QueueUrlParams::KEY_VALUE_SEPARATOR_CHAR + ts

			hash = OpenSSL::HMAC.hexdigest('sha256', secretKey, tokenWithoutHash)
			token = tokenWithoutHash + QueueUrlParams::KEY_VALUE_SEPARATOR_GROUP_CHAR + QueueUrlParams::HASH_KEY + QueueUrlParams::KEY_VALUE_SEPARATOR_CHAR + hash
			return token
		end
	end

	class TestKnownUser < Test::Unit::TestCase
		def test_cancelRequestByLocalConfig
			userInQueueService = UserInQueueServiceMock.new

			cancelConfig = CancelEventConfig.new
			cancelConfig.eventId = "eventId"
			cancelConfig.queueDomain = "queueDomain"
			cancelConfig.version = 1
			cancelConfig.cookieDomain = "cookieDomain"
			cancelConfig.actionName = "CancelAction"

			httpContextMock = HttpContextMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			result = QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", cancelConfig, "customerId", "secretKey", httpContextProvider)

			assert(userInQueueService.validateCancelRequestCalls[0]["targetUrl"] == "targetUrl")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"] == cancelConfig)
			assert(userInQueueService.validateCancelRequestCalls[0]["customerId"] == "customerId")
			assert(userInQueueService.validateCancelRequestCalls[0]["secretKey"] == "secretKey")
			assert(!result.isAjaxResult)
		end

		def test_cancelRequestByLocalConfig_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			cancelConfig = CancelEventConfig.new
			cancelConfig.eventId = "eventId"
			cancelConfig.queueDomain = "queueDomain"
			cancelConfig.version = 1
			cancelConfig.cookieDomain = "cookieDomain"
			cancelConfig.actionName = "CancelAction"

			httpContextMock = HttpContextMock.new
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateCancelRequestResult = RequestValidationResult.new(ActionTypes::CANCEL, "eventId", nil, "http://q.qeuue-it.com", nil, cancelConfig.actionName)

			result = QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", cancelConfig, "customerId", "secretKey", httpContextProvider)

			assert(userInQueueService.validateCancelRequestCalls[0]["targetUrl"] == "http://url")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"] == cancelConfig)
			assert(userInQueueService.validateCancelRequestCalls[0]["customerId"] == "customerId")
			assert(userInQueueService.validateCancelRequestCalls[0]["secretKey"] == "secretKey")
			assert(result.isAjaxResult)
			assert(result.getAjaxRedirectUrl.downcase == "http%3a%2f%2fq.qeuue-it.com")
			assert(result.actionName == cancelConfig.actionName)
		end

		def test_cancelRequestByLocalConfig_nil_QueueDomain
			httpContextMock = HttpContextMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			cancelConfig = CancelEventConfig.new
			cancelConfig.eventId = "eventId"

			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", cancelConfig, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "cancelConfig.queueDomain can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_cancelRequestByLocalConfig_nil_EventId
			httpContextMock = HttpContextMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			cancelConfig = CancelEventConfig.new
			cancelConfig.queueDomain = "queueDomain"

			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", cancelConfig, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "cancelConfig.eventId can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_cancelRequestByLocalConfig_nil_CancelConfig
			httpContextMock = HttpContextMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", nil, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "cancelConfig can not be nil."
			end

			assert(errorThrown)
		end

		def test_cancelRequestByLocalConfig_nil_CustomerId
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", CancelEventConfig.new, nil, "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "customerId can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_cancelRequestByLocalConfig_nil_SeceretKey
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", CancelEventConfig.new, "customerId", nil, httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "secretKey can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_cancelRequestByLocalConfig_nil_TargetUrl
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig(nil, "token", CancelEventConfig.new, "customerId", nil, httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "targetUrl can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_extendQueueCookie_nil_EventId
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.extendQueueCookie(nil, 10, "cookieDomain", false, false, "secretkey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "eventId can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_extendQueueCookie_nil_SecretKey
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.extendQueueCookie("eventId", 10, "cookieDomain", false, false, nil, httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "secretKey can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_extendQueueCookie_Invalid_CookieValidityMinute
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.extendQueueCookie("eventId", "invalidInt", "cookieDomain", false, false, "secrettKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "cookieValidityMinute should be integer greater than 0."
			end

			assert(errorThrown)
		end

		def test_extendQueueCookie_Negative_CookieValidityMinute
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			errorThrown = false

			begin
				QueueIt::KnownUser.extendQueueCookie("eventId", -1, "cookieDomain", false, false, "secrettKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "cookieValidityMinute should be integer greater than 0."
			end

			assert(errorThrown)
		end

		def test_extendQueueCookie
			userInQueueService = UserInQueueServiceMock.new
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			QueueIt::KnownUser.extendQueueCookie("evtId", 10, "domain", true, true, "key", httpContextProvider)

			assert(userInQueueService.extendQueueCookieCalls[0]["eventId"] == "evtId")
			assert(userInQueueService.extendQueueCookieCalls[0]["cookieValidityMinute"] == 10)
			assert(userInQueueService.extendQueueCookieCalls[0]["cookieDomain"] == "domain")
			assert(userInQueueService.extendQueueCookieCalls[0]["isCookieHttpOnly"])
			assert(userInQueueService.extendQueueCookieCalls[0]["isCookieSecure"])
			assert(userInQueueService.extendQueueCookieCalls[0]["secretKey"] == "key")
		end

		def test_resolveQueueRequestByLocalConfig_empty_eventId
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			#queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, "customerid", "secretkey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "queueConfig.eventId can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig_empty_secretKey
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, "customerid", nil, httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "secretKey can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig_empty_queueDomain
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			#queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, "customerid", "secretkey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "queueConfig.queueDomain can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig_empty_customerId
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, nil, "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "customerId can not be nil or empty."
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig_Invalid_extendCookieValidity
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = "not-a-boolean"
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.eql? "queueConfig.extendCookieValidity should be valid boolean."
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig_Invalid_cookieValidityMinute
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = "test"
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.start_with? "queueConfig.cookieValidityMinute should be integer greater than 0"
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig_zero_cookieValidityMinute
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 0
			queueConfig.version = 12

			errorThrown = false

			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targeturl", "queueIttoken", queueConfig, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.start_with? "queueConfig.cookieValidityMinute should be integer greater than 0"
			end

			assert(errorThrown)
		end

		def test_resolveQueueRequestByLocalConfig
			userInQueueService = UserInQueueServiceMock.new
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12
			queueConfig.actionName = "QueueAction"

			result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("target", "token", queueConfig, "id", "key", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]["targetUrl"] == "target")
			assert(userInQueueService.validateQueueRequestCalls[0]["queueitToken"] == "token")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"] == queueConfig)
			assert(userInQueueService.validateQueueRequestCalls[0]["customerId"] == "id")
			assert(userInQueueService.validateQueueRequestCalls[0]["secretKey"] == "key")
			assert(!result.isAjaxResult)
		end

		def test_resolveQueueRequestByLocalConfig_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12
			queueConfig.actionName = "QueueAction"

			httpContextMock = HttpContextMock.new
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateQueueRequestResult = RequestValidationResult.new(ActionTypes::QUEUE, "eventId", nil, "http://q.qeuue-it.com", nil, queueConfig.actionName)

			result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("targetUrl", "token", queueConfig, "customerId", "secretKey", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]["targetUrl"] == "http://url")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"] == queueConfig)
			assert(userInQueueService.validateQueueRequestCalls[0]["customerId"] == "customerId")
			assert(userInQueueService.validateQueueRequestCalls[0]["secretKey"] == "secretKey")
			assert(result.isAjaxResult)
			assert(result.getAjaxRedirectUrl.downcase == "http%3a%2f%2fq.qeuue-it.com")
			assert(result.actionName == queueConfig.actionName)
		end

		def test_validateRequestByIntegrationConfig_empty_currentUrlWithoutQueueITToken
			errorThrown = false
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			begin
				QueueIt::KnownUser.validateRequestByIntegrationConfig("", "queueIttoken", "{}", "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.start_with? "currentUrlWithoutQueueITToken can not be nil or empty"
			end

			assert(errorThrown)
		end

		def test_validateRequestByIntegrationConfig
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					#:ActionType => "Queue", #omitting will default to "Queue"
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						},
						{
							:Operator => "Contains",
							:ValueToCompare => "googlebot",
							:ValidatorType => "UserAgentValidator",
							:IsNegative => false,
							:IsIgnoreCase => false
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "AllowTParameter"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}
			httpContextMock = HttpContextMock.new
			httpContextMock.userAgent = 'googlebot'
			httpContextMock.cookieManager = CookieManagerMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "token", integrationConfigJson, "id", "key", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]["targetUrl"] == "http://test.com?event1=true")
			assert(userInQueueService.validateQueueRequestCalls[0]["queueitToken"] == "token")
			assert(userInQueueService.validateQueueRequestCalls[0]["customerId"] == "id")
			assert(userInQueueService.validateQueueRequestCalls[0]["secretKey"] == "key")

			assert(userInQueueService.validateQueueRequestCalls[0]["config"].queueDomain == "knownusertest.queue-it.net")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].eventId == "event1")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].culture == "")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].layoutName == "Christmas Layout by Queue-it")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].extendCookieValidity)
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].cookieValidityMinute == 20)
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].cookieDomain == ".test.com")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].version == 3)
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].actionName == integrationConfig[:Integrations][0][:Name])
			assert(!result.isAjaxResult)
		end

		def test_validateRequestByIntegrationConfig_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					#:ActionType => "Queue", #omitting will default to "Queue"
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						},
						{
							:Operator => "Contains",
							:ValueToCompare => "googlebot",
							:ValidatorType => "UserAgentValidator",
							:IsNegative => false,
							:IsIgnoreCase => false
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "AllowTParameter"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}
			httpContextMock = HttpContextMock.new
			httpContextMock.userAgent = 'googlebot'
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
			httpContextMock.cookieManager = CookieManagerMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)

			userInQueueService.validateQueueRequestResult = RequestValidationResult.new(ActionTypes::QUEUE, "eventId", nil, "http://q.qeuue-it.com", nil, integrationConfig[:Integrations][0][:Name])

			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "token", integrationConfigJson, "id", "key", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]["targetUrl"] == "http://url")
			assert(userInQueueService.validateQueueRequestCalls[0]["queueitToken"] == "token")
			assert(userInQueueService.validateQueueRequestCalls[0]["customerId"] == "id")
			assert(userInQueueService.validateQueueRequestCalls[0]["secretKey"] == "key")

			assert(userInQueueService.validateQueueRequestCalls[0]["config"].queueDomain == "knownusertest.queue-it.net")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].eventId == "event1")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].culture == "")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].layoutName == "Christmas Layout by Queue-it")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].extendCookieValidity)
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].cookieValidityMinute == 20)
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].cookieDomain == ".test.com")
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].version == 3)
			assert(userInQueueService.validateQueueRequestCalls[0]["config"].actionName == integrationConfig[:Integrations][0][:Name])
			assert(result.isAjaxResult)
			assert(result.getAjaxRedirectUrl.downcase == "http%3a%2f%2fq.qeuue-it.com")
		end

		def test_validateRequestByIntegrationConfig_NotMatch
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
			  :Description => "test",
			  :Integrations => [
			  ],
			  :CustomerId => "knownusertest",
			  :AccountId => "knownusertest",
			  :Version => 3,
			  :PublishDate => "2017-05-15T21:39:12.0076806Z",
			  :ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls.length == 0)
			assert(!result.doRedirect)
		end


		def test_validateRequestByIntegrationConfig_ForcedTargetUrl
			userInQueueService = UserInQueueServiceMock.new
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Queue",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "ForcedTargetUrl",
					:ForcedTargetUrl => "http://test.com"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]['targetUrl'] == "http://test.com")
			assert(!result.isAjaxResult)
		end

		def test_validateRequestByIntegrationConfig_ForcedTargetUrl_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Queue",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "ForcedTargetUrl",
					:ForcedTargetUrl => "http://test.com"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateQueueRequestResult = RequestValidationResult.new(ActionTypes::QUEUE, "eventId", nil, "http://q.qeuue-it.com", nil, integrationConfig[:Integrations][0][:Name])

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]['targetUrl'] == "http://test.com")
			assert(result.isAjaxResult)
			assert(result.getAjaxRedirectUrl.downcase == "http%3a%2f%2fq.qeuue-it.com")
		end

		def test_validateRequestByIntegrationConfig_EventTargetUrl
			userInQueueService = UserInQueueServiceMock.new
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Queue",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "EventTargetUrl"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]['targetUrl'] == "")
			assert(!result.isAjaxResult)
		end

		def test_validateRequestByIntegrationConfig_EventTargetUrl_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Queue",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "EventTargetUrl"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateQueueRequestResult = RequestValidationResult.new(ActionTypes::QUEUE, "eventId", nil, "http://q.qeuue-it.com", nil, integrationConfig[:Integrations][0][:Name])

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateQueueRequestCalls[0]['targetUrl'] == "")
			assert(result.isAjaxResult)
			assert(result.getAjaxRedirectUrl.downcase == "http%3a%2f%2fq.qeuue-it.com")
		end

		def test_validateRequestByIntegrationConfig_CancelAction
			userInQueueService = UserInQueueServiceMock.new
			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Cancel",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateCancelRequestCalls[0]["targetUrl"] == "http://test.com?event1=true")
			assert(userInQueueService.validateCancelRequestCalls[0]["customerId"] == "customerid")
			assert(userInQueueService.validateCancelRequestCalls[0]["secretKey"] == "secretkey")

			assert(userInQueueService.validateCancelRequestCalls[0]["config"].queueDomain == "knownusertest.queue-it.net")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].eventId == "event1")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].cookieDomain == ".test.com")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].version == 3)
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].actionName == integrationConfig[:Integrations][0][:Name])
			assert(!result.isAjaxResult)
		end

		def test_validateRequestByIntegrationConfig_CancelAction_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Cancel",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateCancelRequestResult = RequestValidationResult.new(ActionTypes::CANCEL, "eventId", nil, "http://q.qeuue-it.com", nil, integrationConfig[:Integrations][0][:Name])

			integrationConfigJson = JSON.generate(integrationConfig)
 			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.validateCancelRequestCalls[0]["targetUrl"] == "http://url")
			assert(userInQueueService.validateCancelRequestCalls[0]["customerId"] == "customerid")
			assert(userInQueueService.validateCancelRequestCalls[0]["secretKey"] == "secretkey")

			assert(userInQueueService.validateCancelRequestCalls[0]["config"].queueDomain == "knownusertest.queue-it.net")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].eventId == "event1")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].cookieDomain == ".test.com")
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].version == 3)
			assert(userInQueueService.validateCancelRequestCalls[0]["config"].actionName == integrationConfig[:Integrations][0][:Name])
			assert(result.isAjaxResult)
			assert(result.getAjaxRedirectUrl.downcase == "http%3a%2f%2fq.qeuue-it.com")
		end

		def test_validateRequestByIntegrationConfig_ignoreAction
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Ignore",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.getIgnoreActionResultCalls.length.eql? 1)
			assert(userInQueueService.getIgnoreActionResultCalls[0]["actionName"] == integrationConfig[:Integrations][0][:Name])
			assert(!result.isAjaxResult)
		end

		def test_validateRequestByIntegrationConfig_ignoreAction_AjaxCall
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Ignore",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
			httpContextMock.headers = { "x-queueit-ajaxpageurl" => "http%3a%2f%2furl" }
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)
			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.getIgnoreActionResultCalls.length.eql? 1)
			assert(userInQueueService.getIgnoreActionResultCalls[0]["actionName"] == integrationConfig[:Integrations][0][:Name])
			assert(result.isAjaxResult)
		end

		def test_validateRequestByIntegrationConfig_defaultsTo_ignoreAction
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "some-future-action-type",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)
			QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)

			assert(userInQueueService.getIgnoreActionResultCalls.length.eql? 1)
			assert(userInQueueService.getIgnoreActionResultCalls[0]["actionName"] == integrationConfig[:Integrations][0][:Name])
		end

		def test_ValidateRequestByIntegrationConfig_Debug
			userInQueueService = UserInQueueServiceMock.new

			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					#:ActionType => "Queue", #omitting will default to "Queue"
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:IsCookieHttpOnly => false,
					:IsCookieSecure => false,
					:LayoutName => "Christmas Layout by Queue-it",
					:Culture => "da-DK",
					:ExtendCookieValidity => true,
					:CookieValidityMinute => 20,
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						},
						{
							:Operator => "Contains",
							:ValueToCompare => "googlebot",
							:ValidatorType => "UserAgentValidator",
							:IsNegative => false,
							:IsIgnoreCase => false
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
					:RedirectLogic => "AllowTParameter"
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			httpContextMock = HttpContextMock.new
			httpContextMock.userAgent = "googlebot"
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = JSON.generate(integrationConfig)

			secretKey = "secretKey"
			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", secretKey, false)

			expectedServerTime = Time.now.utc.iso8601
			QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", queueitToken, integrationConfigJson, "customerId", secretKey, httpContextProvider)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|PureUrl=http://test.com?event1=true|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp" +
				"|ConfigVersion=3|MatchedConfig=event1action" +
				"|TargetUrl=http://test.com?event1=true" +
				"|QueueConfig=EventId:event1" +
							"&Version:3" +
							"&QueueDomain:knownusertest.queue-it.net" +
							"&CookieDomain:.test.com" +
							"&IsCookieHttpOnly:false" +
							"&IsCookieSecure:false" +
							"&ExtendCookieValidity:true" +
							"&CookieValidityMinute:20" +
							"&LayoutName:Christmas Layout by Queue-it" +
							"&Culture:da-DK" +
							"&ActionName:" + integrationConfig[:Integrations][0][:Name]

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_ValidateRequestByIntegrationConfig_Debug_WithoutMatch
			userInQueueService = UserInQueueServiceMock.new

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfig =
			{
			  :Description => "test",
			  :Integrations => [
			  ],
			  :CustomerId => "knownusertest",
			  :AccountId => "knownusertest",
			  :Version => 3,
			  :PublishDate => "2017-05-15T21:39:12.0076806Z",
			  :ConfigDataVersion => "1.0.0.1"
			}

			secretKey = "secretKey"
			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", secretKey, false)

			integrationConfigJson = JSON.generate(integrationConfig)
			expectedServerTime = Time.now.utc.iso8601
			QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", queueitToken, integrationConfigJson, "customerId", secretKey, httpContextProvider)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|PureUrl=http://test.com?event1=true|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp" +
				"|ConfigVersion=3|MatchedConfig=NULL"

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_validateRequestByIntegrationConfig_debug_invalid_config_json
			userInQueueService = UserInQueueServiceMock.new

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp" }
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			integrationConfigJson = "{}"
			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", false)

			expectedServerTime = Time.now.utc.iso8601

			errorThrown = false
			begin
				QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", queueitToken, integrationConfigJson, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errorThrown = err.message.start_with? "integrationConfigJson is not valid json."
			end

			assert(errorThrown)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|PureUrl=http://test.com?event1=true" +
				"|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp" +
				"|ConfigVersion=NULL" +
				"|Exception=integrationConfigJson is not valid json."

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_ValidateRequestByIntegrationConfig_Debug_Missing_CustomerId
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", expiredDebugToken, "{}", nil, "secretKey", httpContextProvider)

			assert("https://api2.queue-it.net/diagnostics/connector/error/?code=setup" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ValidateRequestByIntegrationConfig_Debug_Missing_Secretkey
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", expiredDebugToken, "{}", "customerId", nil, httpContextProvider)

			assert("https://api2.queue-it.net/diagnostics/connector/error/?code=setup" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ValidateRequestByIntegrationConfig_Debug_ExpiredToken
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", expiredDebugToken, "{}", "customerId", "secretKey", httpContextProvider)

			assert("https://customerId.api2.queue-it.net/customerId/diagnostics/connector/error/?code=timestamp" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ValidateRequestByIntegrationConfig_Debug_ModifiedToken
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			invalidDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", false) + "invalid-hash"

			result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", invalidDebugToken, "{}", "customerId", "secretKey", httpContextProvider)

			assert("https://customerId.api2.queue-it.net/customerId/diagnostics/connector/error/?code=hash" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ResolveQueueRequestByLocalConfig_Debug
			userInQueueService = UserInQueueServiceMock.new

			queueConfig = QueueEventConfig.new
			queueConfig.eventId = "eventId"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.isCookieHttpOnly = false
			queueConfig.isCookieSecure = false
			queueConfig.version = 12
			queueConfig.actionName = "QueueAction"

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			secretKey = "secretKey"
			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", secretKey, false)

			expectedServerTime = Time.now.utc.iso8601
			QueueIt::KnownUser.resolveQueueRequestByLocalConfig("url", queueitToken, queueConfig, "customerId", secretKey, httpContextProvider)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|TargetUrl=url|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|QueueConfig=EventId:eventId" +
								"&Version:12" +
								"&QueueDomain:queueDomain" +
								"&CookieDomain:cookieDomain" +
								"&IsCookieHttpOnly:false" +
								"&IsCookieSecure:false" +
								"&ExtendCookieValidity:true" +
								"&CookieValidityMinute:10" +
								"&LayoutName:layoutName" +
								"&Culture:culture" +
								"&ActionName:QueueAction" +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp"

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_ResolveQueueRequestByLocalConfig_Debug_NullConfig
			userInQueueService = UserInQueueServiceMock.new

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
  			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", false)
			expectedServerTime = Time.now.utc.iso8601

			errorThrown = false
			begin
				QueueIt::KnownUser.resolveQueueRequestByLocalConfig("http://test.com?event1=true", queueitToken, nil, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errmsg = err.message
				errorThrown = err.message.start_with? "queueConfig can not be nil."
			end

			assert(errorThrown)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|TargetUrl=http://test.com?event1=true" +
				"|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|QueueConfig=NULL" +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp" +
				"|Exception=queueConfig can not be nil."

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_ResolveQueueRequestByLocalConfig_Debug_Missing_CustomerId
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("http://test.com?event1=true", expiredDebugToken, queueConfig, nil, "secretKey", httpContextProvider)

			assert("https://api2.queue-it.net/diagnostics/connector/error/?code=setup" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ResolveQueueRequestByLocalConfig_Debug_Missing_SecretKey
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("http://test.com?event1=true", expiredDebugToken, queueConfig, "customerId", nil, httpContextProvider)

			assert("https://api2.queue-it.net/diagnostics/connector/error/?code=setup" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ResolveQueueRequestByLocalConfig_Debug_ExpiredToken
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("http://test.com?event1=true", expiredDebugToken, queueConfig, "customerId", "secretKey", httpContextProvider)

			assert("https://customerId.api2.queue-it.net/customerId/diagnostics/connector/error/?code=timestamp" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_ResolveQueueRequestByLocalConfig_Debug_ModifiedToken
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			queueConfig = QueueEventConfig.new
			invalidDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", false) + "invalid-hash"

			result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("http://test.com?event1=true", invalidDebugToken, queueConfig, "customerId", "secretKey", httpContextProvider)

			assert("https://customerId.api2.queue-it.net/customerId/diagnostics/connector/error/?code=hash" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_CancelRequestByLocalConfig_Debug
			userInQueueService = UserInQueueServiceMock.new

			cancelConfig = CancelEventConfig.new
			cancelConfig.eventId = "eventId"
			cancelConfig.queueDomain = "queueDomain"
			cancelConfig.version = 1
			cancelConfig.cookieDomain = "cookieDomain"
			cancelConfig.isCookieHttpOnly = false
			cancelConfig.isCookieSecure = false
			cancelConfig.actionName = "CancelAction"

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			secretKey = "secretKey"
			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", secretKey, false)

			expectedServerTime = Time.now.utc.iso8601
			QueueIt::KnownUser.cancelRequestByLocalConfig("url", queueitToken, cancelConfig, "customerId", secretKey, httpContextProvider)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|TargetUrl=url|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|CancelConfig=EventId:eventId" +
								"&Version:1" +
								"&QueueDomain:queueDomain" +
								"&CookieDomain:cookieDomain" +
								"&IsCookieHttpOnly:false" +
								"&IsCookieSecure:false" +
								"&ActionName:" + cancelConfig.actionName +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp"

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_CancelRequestByLocalConfig_Debug_NullConfig
			userInQueueService = UserInQueueServiceMock.new

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			queueitToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", false)
			expectedServerTime = Time.now.utc.iso8601

			errorThrown = false
			begin
				QueueIt::KnownUser.cancelRequestByLocalConfig("http://test.com?event1=true", queueitToken, nil, "customerId", "secretKey", httpContextProvider)
			rescue KnownUserError => err
				errmsg = err.message
				errorThrown = err.message.start_with? "cancelConfig can not be nil."
			end

			assert(errorThrown)

			expectedCookieValue =
				"SdkVersion=" + UserInQueueService::SDK_VERSION +
				"|Runtime=" + RUBY_VERSION.to_s +
				"|TargetUrl=http://test.com?event1=true" +
				"|QueueitToken=" + queueitToken +
				"|OriginalUrl=http://localhost/original_url" +
				"|CancelConfig=NULL" +
				"|ServerUtcTime=" + expectedServerTime +
				"|RequestIP=userIP" +
				"|RequestHttpHeader_Via=v" +
				"|RequestHttpHeader_Forwarded=f" +
				"|RequestHttpHeader_XForwardedFor=xff" +
				"|RequestHttpHeader_XForwardedHost=xfh" +
				"|RequestHttpHeader_XForwardedProto=xfp" +
				"|Exception=cancelConfig can not be nil."

			assert(httpContextMock.cookieManager.cookieList.length == 1)
			actualCookieValue = httpContextMock.cookieManager.getCookie(KnownUser::QUEUEIT_DEBUG_KEY)
			assert(expectedCookieValue.eql?(actualCookieValue))
		end

		def test_CancelRequestByLocalConfig_Debug_Missing_CustomerId
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			cancelConfig = CancelEventConfig.new
			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.cancelRequestByLocalConfig(
				"http://test.com?event1=true", expiredDebugToken, cancelConfig, nil, "secretKey", httpContextProvider)

			assert("https://api2.queue-it.net/diagnostics/connector/error/?code=setup" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_CancelRequestByLocalConfig_Debug_Missing_SecretKey
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			cancelConfig = CancelEventConfig.new
			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.cancelRequestByLocalConfig(
				"http://test.com?event1=true", expiredDebugToken, cancelConfig, "customerId", nil, httpContextProvider)

			assert("https://api2.queue-it.net/diagnostics/connector/error/?code=setup" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_CancelRequestByLocalConfig_Debug_ExpiredToken
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			cancelConfig = CancelEventConfig.new
			expiredDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", true)

			result = QueueIt::KnownUser.cancelRequestByLocalConfig(
				"http://test.com?event1=true", expiredDebugToken, cancelConfig, "customerId", "secretKey", httpContextProvider)

			assert("https://customerId.api2.queue-it.net/customerId/diagnostics/connector/error/?code=timestamp" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_CancelRequestByLocalConfig_Debug_ModifiedToken
			httpContextMock = HttpContextMock.new
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock)

			cancelConfig = CancelEventConfig.new
			invalidDebugToken = QueueITTokenGenerator::generateDebugToken("eventId", "secretKey", false) + "invalid-hash"

			result = QueueIt::KnownUser.cancelRequestByLocalConfig(
				"http://test.com?event1=true", invalidDebugToken, cancelConfig, "customerId", "secretKey", httpContextProvider)

			assert("https://customerId.api2.queue-it.net/customerId/diagnostics/connector/error/?code=hash" == result.redirectUrl)
			assert(httpContextMock.cookieManager.cookieList.length == 0)
		end

		def test_CancelRequestByLocalConfig_Exception_NoDebugToken_NoDebugCookie
			userInQueueService = UserInQueueServiceMock.new

			cancelConfig = CancelEventConfig.new
			cancelConfig.eventId = "eventId"
			cancelConfig.queueDomain = "queueDomain"
			cancelConfig.version = 1
			cancelConfig.cookieDomain = "cookieDomain"
			cancelConfig.actionName = "CancelAction"

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateCancelRequestRaiseException = true
			begin
				result = QueueIt::KnownUser.cancelRequestByLocalConfig("targetUrl", "token", cancelConfig, "customerId", "secretKey", httpContextProvider)
			rescue Exception => e
				assert(e.message == "Exception")
			end
			assert(httpContextMock.cookieManager.cookieList.length == 0)
			assert(userInQueueService.validateCancelRequestCalls.length > 0)
		end

		def test_ValidateRequestByIntegrationConfig_Exception_NoDebugToken_NoDebugCookie
			userInQueueService = UserInQueueServiceMock.new
			integrationConfig =
			{
				:Description => "test",
				:Integrations =>
				[
				{
					:Name => "event1action",
					:ActionType => "Cancel",
					:EventId => "event1",
					:CookieDomain => ".test.com",
					:Triggers =>
					[
					{
						:TriggerParts =>
						[
						{
							:Operator => "Contains",
							:ValueToCompare => "event1",
							:UrlPart => "PageUrl",
							:ValidatorType => "UrlValidator",
							:IsNegative => false,
							:IsIgnoreCase => true
						}
						],
						:LogicalOperator => "And"
					}
					],
					:QueueDomain => "knownusertest.queue-it.net",
				}
				],
				:CustomerId => "knownusertest",
				:AccountId => "knownusertest",
				:Version => 3,
				:PublishDate => "2017-05-15T21:39:12.0076806Z",
				:ConfigDataVersion => "1.0.0.1"
			}

			integrationConfigJson = JSON.generate(integrationConfig)

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateCancelRequestRaiseException = true
			begin
				result = QueueIt::KnownUser.validateRequestByIntegrationConfig("http://test.com?event1=true", "queueIttoken", integrationConfigJson, "customerid", "secretkey", httpContextProvider)
			rescue Exception => e
				assert(e.message == "Exception")
			end
			assert(httpContextMock.cookieManager.cookieList.length == 0)
			assert(userInQueueService.validateCancelRequestCalls.length > 0)
		end

		def test_ResolveQueueRequestByLocalConfig_Exception_NoDebugToken_NoDebugCookie
			userInQueueService = UserInQueueServiceMock.new

			queueConfig = QueueEventConfig.new
			queueConfig.cookieDomain = "cookieDomain"
			queueConfig.layoutName = "layoutName"
			queueConfig.culture = "culture"
			queueConfig.eventId = "eventId"
			queueConfig.queueDomain = "queueDomain"
			queueConfig.extendCookieValidity = true
			queueConfig.cookieValidityMinute = 10
			queueConfig.version = 12
			queueConfig.actionName = "QueueAction"

			httpContextMock = HttpContextMock.new
			httpContextMock.url = "http://localhost/original_url"
			httpContextMock.cookieManager = CookieManagerMock.new
			httpContextMock.userHostAddress = "userIP"
			httpContextMock.headers = {
				"via" => "v",
				"forwarded" => "f",
				"x-forwarded-for" => "xff",
				"x-forwarded-host" => "xfh",
				"x-forwarded-proto" => "xfp"
			}
			httpContextProvider = QueueIt::HttpContextProvider.new(httpContextMock, userInQueueService)

			userInQueueService.validateQueueRequestRaiseException = true
			begin
				result = QueueIt::KnownUser.resolveQueueRequestByLocalConfig("target", "token", queueConfig, "id", "key", httpContextProvider)
			rescue Exception => e
				assert(e.message == "Exception")
			end
			assert(httpContextMock.cookieManager.cookieList.length == 0)
			assert(userInQueueService.validateQueueRequestCalls.length > 0)
		end

		# `private` does not make `def self.` methods private. 3.7.1 had the first eight private, the next four are
		# internal and take a different argument list in 3.8.0, so none of them may become API now.
		def test_internalHelpers_arePrivate
			[:getUserInQueueService, :isQueueAjaxCall, :generateTargetUrl, :convertToInt, :logMoreRequestDetails,
				:setDebugCookie, :_resolveQueueRequestByLocalConfig, :_cancelRequestByLocalConfig,
				:handleQueueAction, :handleCancelAction, :getRealOriginalUrl, :getRuntime,
				:requireHttpContextProvider].each do |name|
				assert(!KnownUser.respond_to?(name), "KnownUser.#{name} must not be public")
				assert(KnownUser.respond_to?(name, true), "KnownUser.#{name} should still exist")
			end
		end

		# 3.3 to 3.6.x passed the Rails request where 3.8.0 wants the provider. The argument count is the
		# same, so the call used to fail later with a NoMethodError that a `rescue StandardError` swallows
		# (every visitor skips the waiting room). It must stop with an error that rescue does not catch.
		def test_entryPoints_calledWithSomethingElseThanAnHttpContextProvider_raiseNotImplementedError
			queueConfig = QueueEventConfig.new
			cancelConfig = CancelEventConfig.new
			[Object.new, nil, "request"].each do |notAProvider|
				calls = {
					"validateRequestByIntegrationConfig" => lambda { KnownUser.validateRequestByIntegrationConfig("http://test.com", "", "{}", "c", "k", notAProvider) },
					"resolveQueueRequestByLocalConfig" => lambda { KnownUser.resolveQueueRequestByLocalConfig("http://test.com", "", queueConfig, "c", "k", notAProvider) },
					"cancelRequestByLocalConfig" => lambda { KnownUser.cancelRequestByLocalConfig("http://test.com", "", cancelConfig, "c", "k", notAProvider) },
					"extendQueueCookie" => lambda { KnownUser.extendQueueCookie("e1", 20, "domain", true, true, "k", notAProvider) }
				}
				calls.each do |methodName, call|
					swallowed = false
					error = assert_raise(NotImplementedError) do
						begin
							call.call
						rescue StandardError
							swallowed = true
						end
					end
					assert(!swallowed, "#{methodName} with #{notAProvider.inspect} was swallowed by rescue StandardError")
					assert(error.message.include?("QueueIt::KnownUser.#{methodName} needs a QueueIt::HttpContextProvider"))
					assert(error.message.include?("got #{notAProvider.class}"))
					assert(error.message.include?("tree/3.8.1#upgrading-from-371"))
				end
			end
		end

		# `HttpContextProvider.new(request)` with a raw Rails request is a provider in the right place whose context
		# has no cookieManager. That used to fail later with a NoMethodError (swallowed by `rescue StandardError`,
		# so every visitor skips the waiting room). It must stop with a NotImplementedError that says what to pass.
		def test_entryPoints_providerWrapsSomethingElseThanAnHttpContext_raiseNotImplementedError
			queueConfig = QueueEventConfig.new
			cancelConfig = CancelEventConfig.new
			rawRequest = Struct.new(:original_url, :cookie_jar).new("http://test.com", {})
			[rawRequest, nil, "request"].each do |notAContext|
				provider = HttpContextProvider.new(notAContext)
				calls = {
					"validateRequestByIntegrationConfig" => lambda { KnownUser.validateRequestByIntegrationConfig("http://test.com", "", "{}", "c", "k", provider) },
					"resolveQueueRequestByLocalConfig" => lambda { KnownUser.resolveQueueRequestByLocalConfig("http://test.com", "", queueConfig, "c", "k", provider) },
					"cancelRequestByLocalConfig" => lambda { KnownUser.cancelRequestByLocalConfig("http://test.com", "", cancelConfig, "c", "k", provider) },
					"extendQueueCookie" => lambda { KnownUser.extendQueueCookie("e1", 20, "domain", true, true, "k", provider) }
				}
				calls.each do |methodName, call|
					swallowed = false
					error = assert_raise(NotImplementedError) do
						begin
							call.call
						rescue StandardError
							swallowed = true
						end
					end
					assert(!swallowed, "#{methodName} with #{notAContext.inspect} was swallowed by rescue StandardError")
					assert(error.message.include?("QueueIt::KnownUser.#{methodName} needs the QueueIt::HttpContextProvider to wrap a QueueIt::IHttpContext"))
					assert(error.message.include?("got #{notAContext.class}"))
					assert(error.message.include?("QueueIt::HttpContextProvider.new(QueueIt::RailsHttpContext.new(request))"))
					assert(error.message.include?("tree/3.8.1#upgrading-from-371"))
				end
			end
		end

		# The provider check must not reject a valid context. RailsHttpContext only reads the request when
		# a method is called, so this gets past the check and stops at the first real validation.
		def test_entryPoints_providerWrapsAnHttpContext_passesTheCheck
			provider = HttpContextProvider.new(RailsHttpContext.new(nil))
			error = assert_raise(KnownUserError) do
				KnownUser.extendQueueCookie("", 20, "domain", true, true, "k", provider)
			end
			assert_equal("eventId can not be nil or empty.", error.message)
		end
	end
end
