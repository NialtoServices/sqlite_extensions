# frozen_string_literal: true

require 'fileutils'
require_relative 'host'
require_relative 'vendored_sources'

module Build
  # Compiles the vendored extension sources into loadable binaries for the machine the build runs on.
  #
  class Compiler
    # @return [String] The directory holding intermediate object files.
    #
    OBJECT_DIRECTORY = File.expand_path('../../tmp/objects', __dir__)

    # Creates a new compiler instance.
    #
    # @param catalogue [Catalogue] The catalogue describing how to compile each extension.
    #
    def initialize(catalogue)
      @catalogue = catalogue
    end

    # @param  name [String] The extension's name.
    # @return      [String] The absolute path the extension's binary is compiled to.
    #
    def binary_path(name)
      File.join(SQLiteExtensions::NATIVE_DIRECTORY, "#{name}.#{SQLiteExtensions::SHARED_LIBRARY_EXTENSION}")
    end

    # @param  name [String]        The extension's name.
    # @return      [Array<String>] Every vendored file the extension's binary is built from.
    #
    def input_paths(name)
      attributes = @catalogue.extensions.fetch(name)
      sqlite_paths = [attributes.fetch('source'), *attributes['companions']].map do |path|
        File.join(VendoredSources::SQLITE_DIRECTORY, path)
      end

      sqlite_paths + bundle_source_paths(attributes)
    end

    # Compiles one extension, with the sources of any libraries it bundles. An extension with `objects` for this CPU
    # compiles its own source once per entry and links every object into the one binary.
    #
    # @param name [String] The extension's name.
    #
    def compile(name)
      attributes = @catalogue.extensions.fetch(name)
      source_path = File.join(VendoredSources::SQLITE_DIRECTORY, attributes.fetch('source'))
      FileUtils.mkdir_p(SQLiteExtensions::NATIVE_DIRECTORY)

      object_flags = attributes.dig(Host.architecture, 'objects')
      return link(name, [source_path, *bundle_source_paths(attributes)]) unless object_flags

      FileUtils.mkdir_p(OBJECT_DIRECTORY)
      objects = object_flags.each_with_index.map do |extra_flags, index|
        object_path = File.join(OBJECT_DIRECTORY, "#{name}-#{index}.o")
        run(Host.compiler, *compiler_flags(attributes), *extra_flags, '-c', source_path, '-o', object_path)
        object_path
      end

      link(name, [*objects, *bundle_source_paths(attributes)])
    end

    private

    # @param name   [String]        The extension's name.
    # @param inputs [Array<String>] The sources or objects to build the binary from.
    #
    def link(name, inputs)
      attributes = @catalogue.extensions.fetch(name)
      run(
        Host.compiler, *compiler_flags(attributes), *Host.shared_library_flags,
        '-o', binary_path(name), *inputs, *linker_flags(attributes)
      )
    end

    # @param  attributes [Hash]          The extension's catalogue entry.
    # @return            [Array<String>] The bundled library sources compiled into the extension.
    #
    def bundle_source_paths(attributes)
      bundles(attributes).flat_map do |name, pin|
        pin.fetch('sources').map { |source| File.join(VendoredSources.bundle_directory(name), source) }
      end
    end

    # @param  attributes [Hash]                     The extension's catalogue entry.
    # @return            [Hash{String => Hash}]     The `bundled` entries of the libraries the extension lists.
    #
    def bundles(attributes)
      Array(attributes['bundles']).to_h { |name| [name, @catalogue.bundled.fetch(name)] }
    end

    # @param  attributes [Hash]          The extension's catalogue entry.
    # @return            [Array<String>] The shared flags, then the extension's own, then those of its bundles.
    #
    def compiler_flags(attributes)
      bundle_flags = bundles(attributes).flat_map do |name, pin|
        [*pin['cflags'], "-I#{VendoredSources.bundle_directory(name)}"]
      end

      [
        *@catalogue.build_setting('cflags'),
        *@catalogue.host_setting(attributes, 'cflags'),
        *bundle_flags,
        "-I#{VendoredSources::SQLITE_DIRECTORY}"
      ]
    end

    # @param  attributes [Hash]          The extension's catalogue entry.
    # @return            [Array<String>] The linker flags and `-l` flags, shared first and then the extension's own.
    #
    def linker_flags(attributes)
      libraries = [*@catalogue.build_setting('link'), *@catalogue.host_setting(attributes, 'link')]

      [
        *@catalogue.build_setting('ldflags'),
        *@catalogue.host_setting(attributes, 'ldflags'),
        *libraries.map { |library| "-l#{library}" }
      ]
    end

    # @param command [Array<String>] The command and its arguments.
    #
    def run(*command)
      puts command.join(' ')
      system(*command) || abort("`#{command.first}` failed.")
    end
  end
end
