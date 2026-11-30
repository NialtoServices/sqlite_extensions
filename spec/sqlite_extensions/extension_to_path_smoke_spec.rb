# frozen_string_literal: true

require 'sqlite3'
require 'tmpdir'

# Loads every compiled binary into the sqlite3 gem's SQLite and runs the smoke test its catalogue entry defines. These
# examples need `rake compile` to have built the binaries for this machine.
#
RSpec.describe SQLiteExtensions::Extension, '#to_path' do
  YAML.load_file(SQLiteExtensions::CATALOGUE_PATH).fetch('extensions').each do |name, attributes|
    context "when #{name} is loaded into SQLite" do
      subject(:result) do
        smoke.fetch('setup', []).each { |statement| database.execute(substitute(statement)) }
        database.get_first_value(substitute(smoke.fetch('sql')))
      end

      let(:extension) { SQLiteExtensions.const_get(attributes.fetch('constant')) }
      let(:smoke)     { attributes.fetch('smoke') }
      let(:directory) { Dir.mktmpdir }

      let(:database) do
        flags = SQLite3::Constants::Open::READWRITE | SQLite3::Constants::Open::CREATE | SQLite3::Constants::Open::URI
        SQLite3::Database.new(':memory:', flags:, extensions: [extension])
      end

      after do
        database.close
        FileUtils.remove_entry(directory)
      end

      it 'is expected to return the smoke test result' do
        expect(result).to eq(smoke.fetch('expect'))
      end

      define_method(:substitute) { |statement| statement.gsub('{directory}', directory) }
    end
  end
end
