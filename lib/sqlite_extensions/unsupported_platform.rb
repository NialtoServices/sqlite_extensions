# frozen_string_literal: true

module SQLiteExtensions
  # Raised when the gem has no compiled binary of an extension for the current platform.
  #
  class UnsupportedPlatform < Error
    # @return [Extension] The extension whose binary is missing.
    #
    attr_reader :extension

    # @return [String] The platform Ruby is running on.
    #
    attr_reader :platform

    # Creates a new error instance.
    #
    # @param extension [Extension] The extension whose binary is missing.
    # @param platform  [String]    The platform Ruby is running on.
    #
    def initialize(extension:, platform: RUBY_PLATFORM)
      @extension = extension
      @platform = platform
      super("sqlite_extensions has no #{extension.name} binary for #{platform} (expected at #{extension.path}).")
    end
  end
end
