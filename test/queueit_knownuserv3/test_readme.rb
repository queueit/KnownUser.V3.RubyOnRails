require 'test/unit'
require_relative '../../lib/queueit_knownuserv3'

module QueueIt
	# The upgrade link in the error messages and in the gem's post-install message points at the
	# "Upgrading from 3.7.1" heading of the README, so it must stay, with the replacements it promises.
	class TestReadme < Test::Unit::TestCase
		README = File.read(File.expand_path("../../../README.md", __FILE__))

		def test_upgradeSection_existsUnderTheAnchorTheLinksUse
			assert(README.lines.map(&:chomp).include?("## Upgrading from 3.7.1"))
		end

		# These four were public in 3.7.1 and are private now: the README must say what to use instead.
		def test_upgradeSection_documentsTheReplacementsOfThePrivatedMethods
			section = README[/^## Upgrading from 3\.7\.1$.*?^## Implementation$/m]
			assert(section)
			[:getRealOriginalUrl, :getRuntime, :handleQueueAction, :handleCancelAction].each do |name|
				assert(section.include?("`#{name}`"), "README does not mention #{name}")
				assert(!KnownUser.respond_to?(name), "#{name} is public again: update the README and the public API test")
			end
			assert(section.include?("httpContextProvider.httpContext.url"))
			assert(section.include?("RUBY_VERSION"))
		end
	end
end
