# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'open-uri'
require 'open3'
require 'openssl'
require 'tmpdir'
require 'yaml'
require_relative 'api_requirements'

module Build
  # The sources kept in vendor/: SQLite's headers and the extension sources under vendor/sqlite, laid out as in SQLite's
  # source tree, and each bundled library under vendor/<name>. Only the files the build uses are kept, each taken from
  # the pin extensions.yml names for it and recorded with its checksum in vendor/manifest.yml.
  #
  class VendoredSources
    # @return [String] The directory holding every vendored file.
    #
    DIRECTORY = File.expand_path('../../vendor', __dir__)

    # @return [String] The directory holding SQLite's vendored headers and extension sources.
    #
    SQLITE_DIRECTORY = File.join(DIRECTORY, 'sqlite')

    # @return [String] The path of the manifest recording where each vendored file came from.
    #
    MANIFEST_PATH = File.join(DIRECTORY, 'manifest.yml')

    # @return [String] The URL template for a file at a commit in SQLite's Git mirror.
    #
    TRUNK_FILE_URL = 'https://raw.githubusercontent.com/sqlite/sqlite/%<commit>s/%<path>s'

    # @return [Array<String>] The headers every extension compiles against, always taken from the release.
    #
    HEADERS = %w[sqlite3.h sqlite3ext.h].freeze

    # @return [String] The public-domain dedication every vendored SQLite file carries, which the README relies on.
    #
    PUBLIC_DOMAIN_NOTICE = 'The author disclaims copyright to this source code.'

    # @param  name [String] The bundled library's name.
    # @return      [String] The directory holding the bundled library's vendored files.
    #
    def self.bundle_directory(name)
      File.join(DIRECTORY, name)
    end

    # Creates a new vendored sources instance.
    #
    # @param catalogue [Catalogue] The catalogue pinning the sources.
    #
    def initialize(catalogue)
      @catalogue = catalogue
    end

    # Replaces vendor/ with fresh copies of the pinned files. Everything is staged first, so a failed download leaves
    # the existing files in place.
    #
    def refresh
      Dir.mktmpdir('sqlite-vendor') do |work_directory|
        staging_directory = File.join(work_directory, 'staging')
        source_tree = unpack_release(work_directory)
        stage_headers(source_tree, work_directory, File.join(staging_directory, 'sqlite'))
        sqlite_origins.each { |path, origin| stage_sqlite_file(path, origin, source_tree, staging_directory) }
        @catalogue.bundled.each { |name, pin| stage_bundle(name, pin, work_directory, staging_directory) }
        write_manifest(staging_directory)

        FileUtils.rm_rf(DIRECTORY)
        FileUtils.mv(staging_directory, DIRECTORY)
      end
    end

    # Aborts with every way vendor/ has drifted from extensions.yml: files from other pins, edited files, trunk pins the
    # rules don't allow, SQLite files without the public-domain dedication, and `minimum_sqlite` values that no longer
    # match what the sources call.
    #
    def verify
      abort('vendor/manifest.yml is missing; run `rake vendor`.') unless File.exist?(MANIFEST_PATH)

      problems = pin_problems + checksum_problems + trunk_rule_problems + licence_problems + minimum_version_problems
      abort("vendor/ does not match extensions.yml:\n  #{problems.join("\n  ")}") unless problems.empty?
    end

    private

    # @return [Hash{String => String}] Each SQLite file to vendor, relative to DIRECTORY, mapped to `release` or
    #   `trunk`. An extension's companions come from the same pin as its source.
    #
    def sqlite_origins
      @sqlite_origins ||= begin
        origins = HEADERS.to_h { |header| ["sqlite/#{header}", 'release'] }

        @catalogue.extensions.each_value do |attributes|
          [attributes.fetch('source'), *attributes['companions']].each do |path|
            origins["sqlite/#{path}"] = attributes.fetch('from')
          end
        end

        origins
      end
    end

    # @return [Boolean] `true` when any extension takes its source from the trunk commit.
    #
    def trunk_used?
      sqlite_origins.value?('trunk')
    end

    # @return [Hash] The parsed contents of vendor/manifest.yml.
    #
    def manifest
      @manifest ||= YAML.load_file(MANIFEST_PATH)
    end

    # @param  work_directory [String] A temporary directory to download and unpack into.
    # @return                [String] The root of the unpacked release source tree.
    #
    def unpack_release(work_directory)
      release = @catalogue.release
      archive = download(release.fetch('url'))
      checksum = OpenSSL::Digest.new('SHA3-256').hexdigest(archive)
      abort("#{release['url']} has SHA3-256 #{checksum}, not the pinned checksum.") unless
        checksum == release.fetch('sha3_256')

      archive_path = File.join(work_directory, 'release.zip')
      File.binwrite(archive_path, archive)
      run('unzip', '-q', archive_path, '-d', work_directory)

      Dir[File.join(work_directory, 'sqlite-src-*')].find { |path| File.directory?(path) } ||
        abort("#{release['url']} did not unpack to a sqlite-src-* directory.")
    end

    # sqlite3.h is generated from src/sqlite.h.in by SQLite's own build, which bootstraps everything it needs, Tcl
    # included, from a C compiler.
    #
    # @param source_tree        [String] The root of the unpacked release source tree.
    # @param work_directory     [String] A temporary directory to run SQLite's build in.
    # @param headers_directory  [String] The staging directory the headers are copied into.
    #
    def stage_headers(source_tree, work_directory, headers_directory)
      build_directory = File.join(work_directory, 'headers')
      FileUtils.mkdir_p([build_directory, headers_directory])
      run(File.join(source_tree, 'configure'), chdir: build_directory)
      run('make', 'sqlite3.h', chdir: build_directory)

      FileUtils.cp(File.join(build_directory, 'sqlite3.h'), headers_directory)
      FileUtils.cp(File.join(source_tree, 'src', 'sqlite3ext.h'), headers_directory)
    end

    # @param path              [String] The file's path relative to DIRECTORY.
    # @param origin            [String] `release` or `trunk`.
    # @param source_tree       [String] The root of the unpacked release source tree.
    # @param staging_directory [String] The directory vendor/ is assembled in.
    #
    def stage_sqlite_file(path, origin, source_tree, staging_directory)
      return if HEADERS.include?(File.basename(path)) && File.dirname(path) == 'sqlite'

      tree_path = path.delete_prefix('sqlite/')
      destination = File.join(staging_directory, path)
      FileUtils.mkdir_p(File.dirname(destination))

      case origin
      when 'release' then FileUtils.cp(File.join(source_tree, tree_path), destination)
      when 'trunk'   then File.binwrite(destination, download(trunk_file_url(tree_path)))
      else abort("#{tree_path} has `from: #{origin}`; it must be `release` or `trunk`.")
      end
    end

    # @param name              [String] The bundled library's name.
    # @param pin               [Hash]   The library's `bundled` entry.
    # @param work_directory    [String] A temporary directory to download and unpack into.
    # @param staging_directory [String] The directory vendor/ is assembled in.
    #
    def stage_bundle(name, pin, work_directory, staging_directory)
      archive = download(pin.fetch('url'))
      checksum = Digest::SHA256.hexdigest(archive)
      abort("#{pin['url']} has SHA-256 #{checksum}, not the pinned checksum.") unless checksum == pin.fetch('sha256')

      unpack_directory = File.join(work_directory, name)
      archive_path = "#{unpack_directory}.tar.gz"
      FileUtils.mkdir_p(unpack_directory)
      File.binwrite(archive_path, archive)
      run('tar', '-xzf', archive_path, '-C', unpack_directory)

      root = Dir[File.join(unpack_directory, '*')].find { |path| File.directory?(path) } ||
             abort("#{pin['url']} did not unpack to a directory.")
      destination = File.join(staging_directory, name)
      FileUtils.mkdir_p(destination)
      FileUtils.cp(Dir[File.join(root, '{LICENSE,*.c,*.h}')], destination)
    end

    # @param  path [String] The file's path within SQLite's source tree.
    # @return      [String] The URL of the file at the pinned trunk commit.
    #
    def trunk_file_url(path)
      format(TRUNK_FILE_URL, commit: @catalogue.trunk_commit, path:)
    end

    # @param staging_directory [String] The directory vendor/ is assembled in.
    #
    def write_manifest(staging_directory)
      origins = sqlite_origins.dup
      @catalogue.bundled.each_key do |name|
        Dir.children(File.join(staging_directory, name)).sort.each { |file| origins["#{name}/#{file}"] = name }
      end

      files = origins.to_h do |path, origin|
        [path, { 'from' => origin, 'sha256' => Digest::SHA256.file(File.join(staging_directory, path)).hexdigest }]
      end

      contents = {
        'release' => @catalogue.release.fetch('version'),
        'trunk_commit' => (@catalogue.trunk_commit if trunk_used?),
        'bundled' => @catalogue.bundled.transform_values { |pin| pin.fetch('version') },
        'files' => files
      }

      File.write(
        File.join(staging_directory, 'manifest.yml'),
        "# Written by `rake vendor` from extensions.yml; do not edit by hand.\n#{contents.to_yaml}"
      )
    end

    # @return [Hash{String => String}] Each file in the manifest mapped to where it came from.
    #
    def recorded_origins
      manifest.fetch('files').transform_values { |file| file.fetch('from') }
    end

    # @return [Array<String>] Ways the vendored files come from different pins than extensions.yml names.
    #
    def pin_problems
      sqlite_pin_problems + bundle_pin_problems + missing_bundle_source_problems
    end

    # @return [Array<String>] Ways the vendored SQLite files differ from the release, trunk commit and origins pinned.
    #
    def sqlite_pin_problems
      problems = []
      release_version = @catalogue.release.fetch('version')

      unless manifest['release'] == release_version
        problems << "it holds SQLite #{manifest['release']}, but the pinned release is #{release_version}"
      end

      if trunk_used? && manifest['trunk_commit'] != @catalogue.trunk_commit
        problems << "its trunk files come from #{manifest['trunk_commit'].inspect}, not #{@catalogue.trunk_commit}"
      end

      recorded_sqlite_origins = recorded_origins.select { |path, _| path.start_with?('sqlite/') }
      problems << 'its SQLite files or their origins differ from the catalogue; run `rake vendor`' unless
        recorded_sqlite_origins == sqlite_origins

      problems
    end

    # @return [Array<String>] Bundled libraries vendored at a version other than the one pinned.
    #
    def bundle_pin_problems
      @catalogue.bundled.filter_map do |name, pin|
        recorded_version = manifest.dig('bundled', name)
        "it holds #{name} #{recorded_version.inspect}, not #{pin['version']}" unless
          recorded_version == pin.fetch('version')
      end
    end

    # @return [Array<String>] Bundled sources the catalogue compiles that were not vendored.
    #
    def missing_bundle_source_problems
      @catalogue.bundled.flat_map do |name, pin|
        pin.fetch('sources').filter_map do |source|
          "#{name}/#{source} is not vendored" unless recorded_origins["#{name}/#{source}"] == name
        end
      end
    end

    # @return [Array<String>] Vendored files whose contents no longer match the manifest.
    #
    def checksum_problems
      manifest.fetch('files').filter_map do |path, file|
        full_path = File.join(DIRECTORY, path)
        next "#{path} is missing" unless File.exist?(full_path)
        next "#{path} has been edited since it was vendored" unless
          Digest::SHA256.file(full_path).hexdigest == file.fetch('sha256')
      end
    end

    # A source may come from trunk only while it declares its own pre-1.0 version, as vec1 does, or when the catalogue
    # entry records why with a `trunk_reason`.
    #
    # @return [Array<String>] Extensions pinned to trunk that the rule does not allow.
    #
    def trunk_rule_problems
      @catalogue.extensions.filter_map do |name, attributes|
        next unless attributes.fetch('from') == 'trunk'
        next if attributes['trunk_reason']

        declared_version = vendored_source(attributes)[/^#\s*define\s+\w+_VERSION\s+"(\d+(?:\.\d+)*)"/, 1]
        next if declared_version && Gem::Version.new(declared_version) < Gem::Version.new('1.0')

        "#{name} comes from trunk, but declares no pre-1.0 version and has no trunk_reason"
      end
    end

    # @return [Array<String>] Vendored SQLite files missing the public-domain dedication, and bundled libraries
    #   vendored without their licence.
    #
    def licence_problems
      sqlite_problems = sqlite_origins.keys.filter_map do |path|
        next if HEADERS.include?(File.basename(path))

        "#{path} no longer carries SQLite's public-domain dedication" unless
          File.read(File.join(DIRECTORY, path)).include?(PUBLIC_DOMAIN_NOTICE)
      end

      bundle_problems = @catalogue.bundled.each_key.filter_map do |name|
        "#{name} was vendored without its LICENSE" unless recorded_origins["#{name}/LICENSE"] == name
      end

      sqlite_problems + bundle_problems
    end

    # @return [Array<String>] Extensions whose `minimum_sqlite` differs from what their source calls.
    #
    def minimum_version_problems
      requirements = APIRequirements.new(File.join(SQLITE_DIRECTORY, 'sqlite3ext.h'))

      @catalogue.extensions.filter_map do |name, attributes|
        source_path = File.join(SQLITE_DIRECTORY, attributes.fetch('source'))
        required = requirements.minimum_version(source_path, include_directories: include_directories(attributes))
        recorded = Gem::Version.new(attributes.fetch('minimum_sqlite'))
        next if required == recorded

        "#{name} has minimum_sqlite '#{recorded}', but its source calls API functions that need SQLite #{required}"
      end
    end

    # @param  attributes [Hash]          The extension's catalogue entry.
    # @return            [Array<String>] The directories holding the headers the extension's source includes.
    #
    def include_directories(attributes)
      [SQLITE_DIRECTORY, *Array(attributes['bundles']).map { |bundle| self.class.bundle_directory(bundle) }]
    end

    # @param  attributes [Hash]   The extension's catalogue entry.
    # @return            [String] The contents of the extension's vendored source.
    #
    def vendored_source(attributes)
      File.read(File.join(SQLITE_DIRECTORY, attributes.fetch('source')))
    end

    # @param  url [String] The URL to download.
    # @return     [String] The downloaded bytes.
    #
    def download(url)
      puts "Downloading #{url}"
      URI.parse(url).open('rb', &:read)
    end

    # @param command [Array<String>] The command and its arguments.
    # @param chdir   [String, nil]   The directory to run it in.
    #
    def run(*command, chdir: nil)
      options = chdir ? { chdir: } : {}
      output, status = Open3.capture2e(*command, **options)
      abort("`#{command.join(' ')}` failed:\n#{output}") unless status.success?
    end
  end
end
