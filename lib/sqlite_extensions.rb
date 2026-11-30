# frozen_string_literal: true

require 'yaml'

require_relative 'sqlite_extensions/constants'
require_relative 'sqlite_extensions/error'
require_relative 'sqlite_extensions/unsupported_platform'
require_relative 'sqlite_extensions/incompatible_sqlite'
require_relative 'sqlite_extensions/extension'

# Precompiled builds of SQLite's first-party loadable extensions. Each extension in the catalogue is exposed as a
# constant (`SQLiteExtensions::Vec1`, `SQLiteExtensions::Spellfix`, …) responding to `#to_path`.
#
module SQLiteExtensions
  # @return [Array<Extension>] Every extension the gem packages, in catalogue order.
  #
  EXTENSIONS = YAML.load_file(CATALOGUE_PATH).fetch('extensions').map do |name, attributes|
    extension = Extension.new(name, minimum_sqlite_version: attributes.fetch('minimum_sqlite'))
    const_set(attributes.fetch('constant'), extension)
  end.freeze
end
