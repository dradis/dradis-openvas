require 'spec_helper'

describe OpenVAS::Result do
  include FixtureLoader

  it "splits the <description> tag in its component fields" do
    xml_doc = load_fixture_file('result.xml')
    result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )
    expect(result.description).to eq(xml_doc.at_xpath('/result/description').text)

    expect(result.summary).to eq("This host is installed with Oracle Java SE JRE and is prone to\nmultiple vulnerabilities.\n\n")
    expect(result.insight).to eq("Multiple flaws are caused by unspecified errors in the following\ncomponents:\n- 2D\n- AWT\n- Sound\n- I18n\n- CORBA\n- Serialization\n\n")
  end

  it "respects paragraphs within the component fields of the <description> value" do
    xml_doc = load_fixture_file('result2.xml')
    result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )
    expect(result.summary).to eq("A weakness has been discovered in Apache web servers that are\nconfigured to use the FileETag directive. Due to the way in which\nApache generates ETag response headers, it may be possible for an\nattacker to obtain sensitive information regarding server files.\nSpecifically, ETag header fields returned to a client contain the\nfile's inode number.\n\nExploitation of this issue may provide an attacker with information\nthat may be used to launch further attacks against a target network.\n\nOpenBSD has released a patch that addresses this issue. Inode numbers\nreturned from the server are now encoded using a private hash to avoid\nthe release of sensitive information.\n")
  end

  it "correctly parses the fringe 'Impact Level' case" do
    xml_doc = load_fixture_file('result.xml')
    result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

    expect(result.impact_level).to eq('System/Application')
  end


  it "correctly parses the last component field in the <description>" do
    xml_doc = load_fixture_file('result2.xml')
    result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

    expect(result.info_gathered).to eq("Inode: 1050855\nSize: 177\n\n")
  end

  context "with newer (GVM) report format, which drops <cve>/<bid>/<xref> in favour of <refs>" do
    it "collects CVE ids from <nvt><refs>" do
      xml_doc = load_fixture_file('result3.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.cve).to eq('CVE-2015-1234, CVE-2015-5678')
    end

    it "collects BID ids from <nvt><refs>" do
      xml_doc = load_fixture_file('result3.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.bid).to eq('12345')
    end

    it "collects the remaining refs, formatted like the legacy <xref> tag" do
      xml_doc = load_fixture_file('result3.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.xref).to eq('URL:https://datatracker.ietf.org/doc/html/rfc1323, DFN-CERT:DFN-CERT-2014-1209')
    end

    it "still prefers the legacy <cve>/<bid>/<xref> tags when present" do
      xml_doc = load_fixture_file('result.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.cve).to eq('CVE-2011-3563, CVE-2012-0499, CVE-2012-0502, CVE-2012-0503, CVE-2012-0505, CVE-2012-0506')
    end

    it "exposes the QoD (Quality of Detection) value" do
      xml_doc = load_fixture_file('result3.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.qod).to eq('80')
    end

    it "exposes the compliance field" do
      xml_doc = load_fixture_file('result3.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.compliance).to eq('undefined')
    end

    it "falls back to the <solution type='...'> attribute for solution_type" do
      xml_doc = load_fixture_file('result3.xml')
      result = OpenVAS::Result.new( xml_doc.at_xpath('/result') )

      expect(result.solution_type).to eq('Mitigation')
    end
  end
end
