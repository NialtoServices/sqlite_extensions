# frozen_string_literal: true

lib = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

require 'sqlite_extensions/constants'

Gem::Specification.new do |spec|
  spec.name = 'sqlite_extensions'
  spec.version = SQLiteExtensions::VERSION
  spec.authors = ['Nialto Services']
  spec.email = ['support@nialtoservices.co.uk']

  spec.summary = "Precompiled builds of SQLite's first-party loadable extensions, including vec1 and spellfix."
  spec.homepage = 'https://github.com/NialtoServices/sqlite_extensions'
  spec.license = 'MIT'

  # `rake native_gem` adds that platform's compiled binaries to this list. `rake ruby_gem` builds the gem as it
  # stands, with none, for platforms that have no platform gem.
  spec.files = Dir['lib/**/*.rb', 'extensions.yml', 'LICENSE', 'README.md']
  spec.require_paths = ['lib']

  spec.required_ruby_version = '>= 3.1.0'

  # RubyGems 3.3.22 is the first to match `-gnu` and `-musl` Linux gems, so an older one would pass over the Linux
  # platform gems and install the gem without binaries.
  spec.required_rubygems_version = '>= 3.3.22'

  spec.metadata['rubygems_mfa_required'] = 'true'
  spec.metadata['yard.run'] = 'yri'
end
