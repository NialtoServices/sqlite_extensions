# frozen_string_literal: true

RSpec.describe SQLiteExtensions do
  YAML.load_file(SQLiteExtensions::CATALOGUE_PATH).fetch('extensions').each do |name, attributes|
    describe "::#{attributes.fetch('constant')}" do
      subject(:extension) { described_class.const_get(attributes.fetch('constant')) }

      it "is expected to be the #{name} extension" do
        expect(extension.name).to eq(name)
      end
    end
  end
end
