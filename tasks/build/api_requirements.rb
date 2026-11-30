# frozen_string_literal: true

require 'open3'
require_relative 'host'

module Build
  # Works out the oldest SQLite an extension can load into. A loadable extension calls SQLite through the function
  # table declared in sqlite3ext.h, which only ever grows, so the extension needs the release that added the newest
  # table entry it uses. Calling an entry the loaded library lacks reads past the end of its table and crashes.
  #
  class APIRequirements
    # Creates a new API requirements instance.
    #
    # @param header_path [String] The path of the sqlite3ext.h to read the function table from.
    #
    def initialize(header_path)
      @header_path = header_path
    end

    # @param  source_path         [String]       The path of the extension's C source.
    # @param  include_directories [Array<String>] Directories to search for the headers the source includes.
    # @return                     [Gem::Version]  The oldest SQLite providing every API function the source calls.
    #
    def minimum_version(source_path, include_directories:)
      versions = called_functions(source_path, include_directories:).map do |function|
        function_versions.fetch(function) { abort("#{source_path} calls `#{function}`, which #{@header_path} lacks.") }
      end

      versions.max || oldest_marked_version
    end

    private

    # sqlite3ext.h turns each `sqlite3_foo(...)` call into `sqlite3_api->foo(...)`, so the preprocessed source names
    # every table entry the extension uses.
    #
    # @param  source_path         [String]        The path of the extension's C source.
    # @param  include_directories [Array<String>] Directories to search for the headers the source includes.
    # @return                     [Array<String>] The function table entries the source calls.
    #
    def called_functions(source_path, include_directories:)
      include_flags = include_directories.map { |directory| "-I#{directory}" }
      output, status = Open3.capture2e(Host.compiler, '-E', '-DNDEBUG', *include_flags, source_path)
      abort("Could not preprocess #{source_path}:\n#{output}") unless status.success?

      output.scan(/sqlite3_api->(\w+)/).flatten.uniq
    end

    # Entries declared before the header's first `Version 3.x.y and later` marker predate it, so they are mapped to that
    # first marked version, which is the oldest release this method can vouch for.
    #
    # @return [Hash{String => Gem::Version}] The release that added each function table entry.
    #
    def function_versions
      @function_versions ||= begin
        versions = {}
        current_version = nil

        function_table_lines.each do |line|
          marker = line[/Version (3\.\d+\.\d+) and later/, 1]
          current_version = Gem::Version.new(marker) if marker

          entry = line[/\(\s*(?:SQLITE_CDECL\s*)?\*\s*(\w+)\s*\)\s*\(/, 1]
          versions[entry] = current_version || oldest_marked_version if entry
        end

        versions
      end
    end

    # @return [Gem::Version] The oldest release named by a version marker in the function table.
    #
    def oldest_marked_version
      @oldest_marked_version ||= Gem::Version.new(function_table_lines.join[/Version (3\.\d+\.\d+) and later/, 1])
    end

    # @return [Array<String>] The lines of the `sqlite3_api_routines` struct declaration.
    #
    def function_table_lines
      @function_table_lines ||= File.readlines(@header_path)
                                    .drop_while { |line| !line.start_with?('struct sqlite3_api_routines') }
                                    .take_while { |line| !line.start_with?('};') }
    end
  end
end
