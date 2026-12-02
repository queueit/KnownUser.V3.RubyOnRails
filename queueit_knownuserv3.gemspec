# coding: utf-8
lib = File.expand_path('../lib', __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'queueit_knownuserv3/user_in_queue_service'

Gem::Specification.new do |spec|
  spec.name          = "queueit_knownuserv3"
  spec.version       = QueueIt::UserInQueueService::SDK_VERSION_NO
  spec.authors       = ["Queue-it"]
  spec.email         = ["support@queue-it.com"]
  spec.licenses      = "MIT"
  spec.summary       = %q{ Gem for implementing Queue-it KnownUser V3}
  spec.homepage      = "https://www.queue-it.com/"
  spec.metadata      = {
    "source_code_uri" => "https://github.com/queueit/KnownUser.V3.RubyOnRails",
    "changelog_uri"   => "https://github.com/queueit/KnownUser.V3.RubyOnRails/releases"
  }

  # Prevent pushing this gem to RubyGems.org by setting 'allowed_push_host', or
  # delete this section to allow pushing this gem to any host.

  # if spec.respond_to?(:metadata)
  #   spec.metadata['allowed_push_host'] = "TODO: Set to 'http://mygemserver.com'"
  # else
  #   raise "RubyGems 2.0 or newer is required to protect against public gem pushes."
  # end

  spec.files         = Dir["lib/**/*.rb", "LICENSE", "README.md"]
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
end
