require 'spec_helper'

describe Dradis::Plugins::OpenVAS::FieldProcessor do
  include FixtureLoader

  let(:xml_doc) { load_fixture_file('result.xml') }
  let(:processor) { described_class.new(data: xml_doc.at_xpath('/result')) }

  it 'returns n/a for a tag that is missing entirely' do
    expect(processor.value(field: 'result.vuldetect')).to eq('n/a')
  end

  it 'returns n/a for a tag that is present but empty, instead of a blank string' do
    expect(processor.value(field: 'result.notes')).to eq('n/a')
    expect(processor.value(field: 'result.overrides')).to eq('n/a')
  end

  it 'returns the real value when the tag has content' do
    expect(processor.value(field: 'result.threat')).to eq('High')
  end
end
