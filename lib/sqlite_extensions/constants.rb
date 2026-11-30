# frozen_string_literal: true

module SQLiteExtensions
  # @return [String] The gem's semantic version number.
  #
  VERSION = '0.1.0'

  # @return [String] The path of the catalogue describing every extension the gem packages.
  #
  CATALOGUE_PATH = File.expand_path('../../extensions.yml', __dir__)

  # @return [String] The directory holding the compiled extension binaries.
  #
  NATIVE_DIRECTORY = File.expand_path('native', __dir__)

  # @return [String] The file extension SQLite expects on a loadable extension on this platform.
  #
  SHARED_LIBRARY_EXTENSION =
    case RUBY_PLATFORM
    when /darwin/             then 'dylib'
    when /mingw|mswin|cygwin/ then 'dll'
    else 'so'
    end
end
