# frozen_string_literal: true

require 'rspec/core/rake_task'
require_relative 'tasks/build/catalogue'
require_relative 'tasks/build/compiler'
require_relative 'tasks/build/host'
require_relative 'tasks/build/vendored_sources'

catalogue = Build::Catalogue.load
compiler = Build::Compiler.new(catalogue)

desc 'Download the SQLite sources pinned in extensions.yml into vendor/'
task :vendor do
  Build::VendoredSources.new(catalogue).refresh
  Rake::Task['vendor:verify'].invoke
end

namespace :vendor do
  desc 'Check vendor/ against the pins, trunk rule and minimum SQLite versions in extensions.yml'
  task :verify do
    Build::VendoredSources.new(catalogue).verify
  end
end

binaries = catalogue.extensions.keys.map do |name|
  prerequisites = [*compiler.input_paths(name), SQLiteExtensions::CATALOGUE_PATH, Build::VendoredSources::MANIFEST_PATH]
  file(compiler.binary_path(name) => prerequisites) { compiler.compile(name) }
  compiler.binary_path(name)
end

desc 'Compile every extension for this machine into lib/sqlite_extensions/native'
task compile: ['vendor:verify', *binaries]

RSpec::Core::RakeTask.new(:spec)

desc 'Load every compiled extension into SQLite and run its catalogue smoke test'
RSpec::Core::RakeTask.new(:smoke) do |task|
  task.pattern = 'spec/sqlite_extensions/extension_to_path_smoke_spec.rb'
end

Rake::Task[:spec].enhance([:compile])
Rake::Task[:smoke].enhance([:compile])

gem_specification = -> { Gem::Specification.load('sqlite_extensions.gemspec') }

package_gem = lambda do |specification|
  require 'rubygems/package'

  FileUtils.mkdir_p('pkg')
  FileUtils.mv(Gem::Package.build(specification), 'pkg')
end

desc 'Build the gem for this machine, with its compiled binaries, into pkg/'
task native_gem: :compile do
  specification = gem_specification.call
  specification.platform = Build::Host.gem_platform
  specification.files += binaries.map { |path| path.delete_prefix("#{__dir__}/") }

  package_gem.call(specification)
end

# Bundler and RubyGems fall back to this gem on a platform with no platform gem, so a Gemfile always resolves, and
# each extension's `#to_path` raises SQLiteExtensions::UnsupportedPlatform there instead.
desc 'Build the gem without binaries, for platforms with no platform gem, into pkg/'
task :ruby_gem do
  package_gem.call(gem_specification.call)
end

task default: :spec
