# frozen_string_literal: true

require 'yaml'
require_relative '../../lib/sqlite_extensions/constants'
require_relative 'host'

module Build
  # The build-time view of extensions.yml: the pinned sources and how to compile each extension.
  #
  class Catalogue
    # @return [Hash] The parsed contents of extensions.yml.
    #
    attr_reader :data

    # @return [Catalogue] The catalogue as currently written in extensions.yml.
    #
    def self.load
      new(YAML.load_file(SQLiteExtensions::CATALOGUE_PATH))
    end

    # Creates a new catalogue instance.
    #
    # @param data [Hash] The parsed contents of extensions.yml.
    #
    def initialize(data)
      @data = data
    end

    # @return [Hash] The pinned SQLite release: its `version`, `url` and `sha3_256`.
    #
    def release
      data.fetch('release')
    end

    # @return [String] The pinned commit in SQLite's Git mirror.
    #
    def trunk_commit
      data.fetch('trunk').fetch('commit')
    end

    # @return [Hash{String => Hash}] Each bundled library's pin and build settings, keyed by its name.
    #
    def bundled
      data.fetch('bundled', {})
    end

    # @return [Hash{String => Hash}] Each extension's attributes, keyed by its name.
    #
    def extensions
      data.fetch('extensions')
    end

    # Collects one setting from a catalogue section and from its sections for the host's OS and CPU, in that order.
    #
    # @param  section [Hash]   The `build` section or an extension's entry.
    # @param  key     [String] The setting to collect, such as `cflags` or `link`.
    # @return         [Array]  The values from the section, then its OS section, then its CPU section.
    #
    def host_setting(section, key)
      [*section[key], *section.dig(Host.os, key), *section.dig(Host.architecture, key)]
    end

    # @param  key [String] The setting to collect, such as `cflags` or `link`.
    # @return     [Array]  The `build` section's values for the host.
    #
    def build_setting(key)
      host_setting(data.fetch('build'), key)
    end
  end
end
