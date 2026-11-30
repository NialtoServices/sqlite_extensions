# frozen_string_literal: true

# Loads every extension from the installed sqlite_extensions gem, rather than from a source checkout, to prove the
# platform gem carries working binaries. Run it outside the repository so Bundler and the checkout's lib/ stay out of
# the way.

require 'sqlite3'
require 'sqlite_extensions'

SQLiteExtensions::EXTENSIONS.each do |extension|
  SQLite3::Database.new(':memory:', extensions: [extension]).close
  puts "Loaded #{extension.name} from #{extension.to_path}"
end
