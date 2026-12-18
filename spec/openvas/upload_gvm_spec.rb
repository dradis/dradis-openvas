require 'spec_helper'

describe 'Openvas upload plugin' do
  describe 'importer' do
    before(:each) do
      # Stub template service
      templates_dir = File.expand_path('../../../templates', __FILE__)
      expect_any_instance_of(Dradis::Plugins::TemplateService)
      .to receive(:default_templates_dir).and_return(templates_dir)

      plugin = Dradis::Plugins::OpenVAS

      @content_service = Dradis::Plugins::ContentService::Base.new(plugin: plugin)

      allow(@content_service).to receive(:create_note) do |args|
        OpenStruct.new(args)
      end
      allow(@content_service).to receive(:create_node) do |args|
        double('node', args).as_null_object
      end
      allow(@content_service).to receive(:create_issue) do |args|
        OpenStruct.new(args)
      end
      allow(@content_service).to receive(:create_evidence) do |args|
        OpenStruct.new(args)
      end

      @importer = plugin::Importer.new(
        content_service: @content_service
      )
    end

    context 'newer (GVM) report output' do
      it 'parses the node label, hostname and asset id' do
        node = double('node')
        allow(node).to receive(:save!)
        expect(node).to receive(:set_property).with(:hostname, 'www.example.com')
        expect(node).to receive(:set_property).with(:asset_id, '6bdff458-a5c6-4484-9080-a653bc32151a')

        expect(@content_service).to receive(:create_node) do |args|
          expect(args[:label]).to eq('10.10.10.10')
          expect(args[:type]).to eq(:host)

          node
        end

        @importer.import(file: File.expand_path('../fixtures/files/report_gvm.xml', __dir__))
      end

      it 'creates an issue keyed off the nvt oid' do
        expect(@content_service).to receive(:create_issue) do |args|
          expect(args[:id]).to eq('1.3.6.1.4.1.25623.1.0.80091')

          OpenStruct.new(args)
        end

        @importer.import(file: File.expand_path('../fixtures/files/report_gvm.xml', __dir__))
      end
    end
  end
end
