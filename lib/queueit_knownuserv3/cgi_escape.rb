# CGI.escape and CGI.unescape are the only parts of the cgi library this gem uses.
# Ruby 4.0 removed the cgi library, and `require 'cgi'` there warns (and warns while the gemspec is
# evaluated, because the gemspec loads the gem). Ruby 4.0 keeps cgi/escape, which has both methods.
# On Ruby 3.x, cgi/escape alone is not enough: CGI.unescape raises a NameError without the full library.
if RUBY_VERSION.split(".").first.to_i >= 4
	require 'cgi/escape'
else
	require 'cgi'
end
