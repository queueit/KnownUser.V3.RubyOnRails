require 'test/unit'
require 'open3'
require 'rbconfig'

module QueueIt
	# Ruby 4.0 removed the cgi library: `require 'cgi'` prints a warning there, also while a gemspec that loads
	# the gem is evaluated. These tests load the gem in a clean Ruby process (the other test files already
	# loaded cgi) with warnings on, so a plain `require 'cgi'` coming back fails on Ruby 4.0.
	class TestRubyWarnings < Test::Unit::TestCase
		LIB = File.expand_path("../../../lib/queueit_knownuserv3", __FILE__)
		GEMSPEC = File.expand_path("../../../queueit_knownuserv3.gemspec", __FILE__)

		def runRuby(script, *args)
			stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-W", "-e", script, *args)
			assert(status.success?, "ruby failed: #{stderr}")
			[stdout, stderr]
		end

		def test_requireGem_printsNoCgiWarning
			_, stderr = runRuby("require ARGV[0]", LIB)
			assert(!stderr.downcase.include?("cgi"), "unexpected warning: #{stderr}")
		end

		def test_evaluateGemspec_printsNoCgiWarning
			# Gem::Specification.load returns nil on a broken gemspec and the process still exits 0, so check it.
			_, stderr = runRuby("exit(Gem::Specification.load(ARGV[0]) ? 0 : 1)", GEMSPEC)
			assert(!stderr.downcase.include?("cgi"), "unexpected warning: #{stderr}")
		end

		# cgi/escape alone is not a fix on Ruby 3.x: CGI.unescape raises a NameError there.
		def test_escapeAndUnescape_workWithoutRequiringCgiFirst
			stdout, _ = runRuby("require ARGV[0]; puts CGI.escape('a b/~é'); puts CGI.unescape('a%20b+c%C3%A9')", LIB)
			assert_equal(["a+b%2F~%C3%A9", "a b cé"], stdout.lines.map(&:chomp))
		end
	end
end
