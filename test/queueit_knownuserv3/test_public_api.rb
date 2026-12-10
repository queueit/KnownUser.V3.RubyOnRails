require 'test/unit'
require 'json'
require 'rbconfig'
require_relative '../../lib/queueit_knownuserv3'

module QueueIt
	# Whatever is public when a version is published is API that cannot be hidden again without a breaking
	# change. This test fails when a constant or class method becomes public (or disappears), so that it is a
	# decision in a review and not an accident, for example a helper under a `private` that does not apply to
	# `def self.` methods. If you add public API on purpose, add it here and document it in the README.
	class TestPublicApi < Test::Unit::TestCase
		EXPECTED_CONSTANTS = [:ActionTypes, :CancelEventConfig, :ComparisonOperatorHelper, :ConnectorDiagnostics,
			:CookieManager, :CookieValidatorHelper, :HttpContextProvider, :HttpHeaderValidatorHelper, :IHttpContext,
			:IntegrationEvaluator, :KnownUser, :KnownUserError, :QueueEventConfig, :QueueUrlParams, :RailsHttpContext,
			:RequestBodyValidatorHelper, :RequestValidationResult, :SDKInitializer, :StateInfo, :UrlValidatorHelper,
			:UserAgentValidatorHelper, :UserInQueueService, :UserInQueueStateCookieRepository, :Utils]

		EXPECTED_CLASS_METHODS = {
			ComparisonOperatorHelper: [:contains, :containsAny, :equals, :equalsAny, :evaluate],
			ConnectorDiagnostics: [:verify],
			CookieValidatorHelper: [:evaluate],
			# httpContext and setHttpContext only raise NotImplementedError: they were removed in 3.8.0.
			HttpContextProvider: [:httpContext, :setHttpContext],
			HttpHeaderValidatorHelper: [:evaluate],
			KnownUser: [:cancelRequestByLocalConfig, :extendQueueCookie, :resolveQueueRequestByLocalConfig,
				:validateRequestByIntegrationConfig],
			QueueUrlParams: [:extractQueueParams],
			RequestBodyValidatorHelper: [:evaluate],
			SDKInitializer: [:setHttpContext],
			UrlValidatorHelper: [:evaluate, :getUrlPart],
			UserAgentValidatorHelper: [:evaluate],
			UserInQueueStateCookieRepository: [:getCookieKey],
			Utils: [:getParameterByName, :isNilOrEmpty, :toString, :urlDecode, :urlEncode]
		}

		# The other test files define mocks inside QueueIt, so the surface is read in a clean Ruby process.
		SURFACE_SCRIPT = <<~'RUBY'
			require 'json'
			require ARGV[0]
			surface = {
				"constants" => QueueIt.constants.sort,
				"moduleMethods" => QueueIt.singleton_methods,
				"classMethods" => {},
				"providerInstanceMethods" => QueueIt::HttpContextProvider.public_instance_methods(false).sort
			}
			QueueIt.constants.sort.each do |name|
				methods = QueueIt.const_get(name).singleton_methods(false).sort
				surface["classMethods"][name] = methods unless methods.empty?
			end
			puts JSON.generate(surface)
		RUBY

		def surface
			@surface ||= begin
				lib = File.expand_path("../../../lib/queueit_knownuserv3", __FILE__)
				output = IO.popen([RbConfig.ruby, "-e", SURFACE_SCRIPT, lib], &:read)
				assert($?.success?, "could not load the gem in a clean Ruby process")
				JSON.parse(output)
			end
		end

		def test_constants_areTheDocumentedOnes
			assert_equal(EXPECTED_CONSTANTS.map(&:to_s), surface["constants"])
		end

		def test_classMethods_areTheDocumentedOnes
			expected = EXPECTED_CLASS_METHODS.map { |name, methods| [name.to_s, methods.map(&:to_s)] }.to_h
			assert_equal(expected, surface["classMethods"])
		end

		def test_moduleHasNoPublicMethods
			assert_equal([], surface["moduleMethods"])
		end

		def test_httpContextProvider_instanceMethods_areTheDocumentedOnes
			assert_equal(["httpContext", "userInQueueService"], surface["providerInstanceMethods"])
		end
	end
end
