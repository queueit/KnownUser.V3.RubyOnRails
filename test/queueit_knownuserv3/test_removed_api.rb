require 'test/unit'
require_relative '../../lib/queueit_knownuserv3'

module QueueIt
	# Code written for 3.7.1 sets the HTTP context globally. That API is gone in 3.8.0 and must fail loudly.
	class TestRemovedApi < Test::Unit::TestCase
		UPGRADE_NOTES_LINK = "https://github.com/queueit/KnownUser.V3.RubyOnRails/tree/3.8.0#upgrading-from-371"

		def test_SDKInitializer_setHttpContext_raisesNotImplementedErrorWithUpgradeLink
			error = assert_raise(NotImplementedError) do
				QueueIt::SDKInitializer.setHttpContext(QueueIt::RailsHttpContext.new(nil))
			end
			assert(error.message.include?("QueueIt::SDKInitializer.setHttpContext was removed"))
			assert(error.message.include?(UPGRADE_NOTES_LINK))
		end

		def test_HttpContextProvider_setHttpContext_raisesNotImplementedErrorWithUpgradeLink
			error = assert_raise(NotImplementedError) do
				QueueIt::HttpContextProvider::setHttpContext(QueueIt::RailsHttpContext.new(nil))
			end
			assert(error.message.include?("QueueIt::HttpContextProvider.setHttpContext was removed"))
			assert(error.message.include?(UPGRADE_NOTES_LINK))
		end

		# 3.7.1 also had this class method, to read the global context.
		def test_HttpContextProvider_httpContextClassMethod_raisesNotImplementedErrorWithUpgradeLink
			error = assert_raise(NotImplementedError) do
				QueueIt::HttpContextProvider.httpContext
			end
			assert(error.message.include?("QueueIt::HttpContextProvider.httpContext was removed"))
			assert(error.message.include?(UPGRADE_NOTES_LINK))
		end

		# The 3.7.1 sample wraps the connector in `rescue StandardError` and only prints the message.
		# The error must get past that rescue, or every visitor skips the waiting room.
		def test_removedApi_isNotSwallowedByRescueStandardError
			swallowed = false
			assert_raise(NotImplementedError) do
				begin
					QueueIt::SDKInitializer.setHttpContext(nil)
				rescue StandardError
					swallowed = true
				end
			end
			assert(!swallowed)
		end

		# Only the two stubs may be new public API. The helpers behind them stay internal to the gem.
		def test_messageHelpers_arePrivateConstants
			assert_raise(NameError) { QueueIt::UPGRADE_NOTES_URL }
			assert_raise(NameError) { QueueIt::REMOVED_SET_HTTP_CONTEXT }
		end
	end
end
