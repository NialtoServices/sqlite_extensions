# frozen_string_literal: true

# Checks the installed gem built by `rake ruby_gem`, which carries no binaries: it still lists every extension, and
# each one raises UnsupportedPlatform rather than handing SQLite a missing file. Run it outside the repository so
# Bundler and the checkout's lib/ stay out of the way.

require 'sqlite3'
require 'sqlite_extensions'

SQLiteExtensions::EXTENSIONS.each do |extension|
  extension.to_path
  abort "#{extension.name} has a binary at #{extension.path}, but this gem should carry none."
rescue SQLiteExtensions::UnsupportedPlatform => error
  puts error.message
end
