# open cmd in current folder knownuser-v3-ruby and run following commands
# docker build -f ./test/Dockerfile -t img-rails-tests-app .
# docker build -f ./test/Dockerfile --build-arg RUBY_VERSION=4.0 -t img-rails-tests-app .

# CI also builds this with --build-arg RUBY_VERSION=3.0 (the lower bound) and 4.0, see pipelines/ci-build.yml.
ARG RUBY_VERSION=3.4
FROM ruby:${RUBY_VERSION}

# No OS packages: the gem and test-unit are pure Ruby. The old apt-get step (build-essential, libpq-dev, nodejs) is gone
# because it fails on the ruby:3.0 image (Debian bullseye no longer serves libnode72).

RUN mkdir /app
WORKDIR /app

COPY Gemfile queueit_knownuserv3.gemspec /app/
COPY lib/ /app/lib/
RUN bundle install

COPY . /app

RUN ruby ./test/test_queueit_knownuserv3.rb