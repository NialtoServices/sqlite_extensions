# frozen_string_literal: true

module SQLiteExtensions
  # A packaged SQLite extension. It responds to `#to_path`, so it can be passed anywhere the sqlite3 gem accepts an
  # extension, such as `SQLite3::Database#load_extension` or the `extensions:` option of `SQLite3::Database.new`.
  #
  class Extension
    # @return [String] The extension's name, which is also the base name of its binary.
    #
    attr_reader :name

    # @return [Gem::Version] The oldest SQLite that provides every API function the extension calls.
    #
    attr_reader :minimum_sqlite_version

    # Creates a new extension instance.
    #
    # @param name                   [String] The extension's name, which is also the base name of its binary.
    # @param minimum_sqlite_version [String] The oldest SQLite that provides every API function the extension calls.
    # @param directory              [String] The directory holding the extension's binary.
    #
    def initialize(name, minimum_sqlite_version:, directory: NATIVE_DIRECTORY)
      @name = name
      @minimum_sqlite_version = Gem::Version.new(minimum_sqlite_version)
      @directory = directory
      freeze
    end

    # @return [String] The absolute path of the extension's binary, whether or not it exists.
    #
    def path
      File.join(@directory, "#{name}.#{SHARED_LIBRARY_EXTENSION}")
    end

    # Returns the path of the extension's binary, once it is known to be safe to load.
    #
    # @return [String] The absolute path of the extension's binary.
    #
    # @raise [UnsupportedPlatform] When there is no binary of the extension for this platform.
    # @raise [IncompatibleSQLite]  When the SQLite loaded by the sqlite3 gem is older than the extension needs.
    #
    def to_path
      raise UnsupportedPlatform.new(extension: self) unless File.exist?(path)

      loaded_version = loaded_sqlite_version
      raise IncompatibleSQLite.new(extension: self, loaded_version:) if loaded_version&.<(minimum_sqlite_version)

      path
    end

    # @return [String] A short description of the extension for debugging.
    #
    def inspect
      "#<#{self.class.name} #{name}>"
    end

    private

    # The binaries load into any SQLite host, so the sqlite3 gem is not a dependency; without it loaded there is no
    # version to check against.
    #
    # @return [Gem::Version, nil] The version of the SQLite library the sqlite3 gem has loaded, if it is loaded.
    #
    def loaded_sqlite_version
      return unless defined?(::SQLite3::SQLITE_LOADED_VERSION)

      Gem::Version.new(::SQLite3::SQLITE_LOADED_VERSION)
    end
  end
end
