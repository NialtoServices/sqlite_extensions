# frozen_string_literal: true

module SQLiteExtensions
  # Raised when the SQLite library loaded into the process is older than an extension needs. Loading the extension
  # anyway would crash the process the first time it called an API function that library lacks.
  #
  class IncompatibleSQLite < Error
    # @return [Extension] The extension that cannot be loaded.
    #
    attr_reader :extension

    # @return [Gem::Version] The version of the SQLite library loaded into the process.
    #
    attr_reader :loaded_version

    # Creates a new error instance.
    #
    # @param extension      [Extension]    The extension that cannot be loaded.
    # @param loaded_version [Gem::Version] The version of the SQLite library loaded into the process.
    #
    def initialize(extension:, loaded_version:)
      @extension = extension
      @loaded_version = loaded_version
      super(
        "#{extension.name} needs SQLite #{extension.minimum_sqlite_version} or newer, " \
        "but the sqlite3 gem has loaded SQLite #{loaded_version}."
      )
    end
  end
end
