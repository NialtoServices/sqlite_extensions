# frozen_string_literal: true

require 'tmpdir'

RSpec.describe SQLiteExtensions::Extension do
  subject(:extension) { described_class.new('example', minimum_sqlite_version: '3.38.0', directory:) }

  let(:directory)   { Dir.mktmpdir }
  let(:binary_path) { File.join(directory, "example.#{SQLiteExtensions::SHARED_LIBRARY_EXTENSION}") }

  after { FileUtils.remove_entry(directory) }

  describe '#to_path' do
    subject(:to_path) { extension.to_path }

    context 'when the binary exists and the loaded SQLite is new enough' do
      before do
        FileUtils.touch(binary_path)
        stub_const('SQLite3::SQLITE_LOADED_VERSION', '3.38.0')
      end

      it { is_expected.to eq(binary_path) }
    end

    context 'when the binary does not exist' do
      it 'is expected to raise UnsupportedPlatform' do
        expect { to_path }.to raise_exception(SQLiteExtensions::UnsupportedPlatform)
      end
    end

    context 'when the loaded SQLite is older than the extension needs' do
      before do
        FileUtils.touch(binary_path)
        stub_const('SQLite3::SQLITE_LOADED_VERSION', '3.37.2')
      end

      it 'is expected to raise IncompatibleSQLite' do
        expect { to_path }.to raise_exception(SQLiteExtensions::IncompatibleSQLite)
      end
    end

    context 'when the sqlite3 gem is not loaded' do
      before do
        FileUtils.touch(binary_path)
        hide_const('SQLite3')
      end

      it { is_expected.to eq(binary_path) }
    end
  end
end
