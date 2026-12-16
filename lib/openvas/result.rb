module OpenVAS
  # This class represents each of the /report/report/results/result elements in
  # the OpenVAS XML document.
  #
  # It provides a convenient way to access the information scattered all over
  # the XML in attributes and nested tags.
  #
  # Instead of providing separate methods for each supported property we rely
  # on Ruby's #method_missing to do most of the work.
  class Result

    # Accepts an XML node from Nokogiri::XML.
    def initialize(xml_node)
      @xml = xml_node
    end

    # List of supported tags. They can be attributes, simple descendans or
    # collections (e.g. <bid/>, <cve/>, <xref/>)
    def supported_tags
      [
        # attributes
        # NONE

        # simple tags
        :port, :threat, :description, :original_threat, :notes, :overrides,
        :compliance,

        # nested tags
        :name, :cvss_base, :risk_factor, :cve, :bid, :xref, :qod,

        # fields inside :tags
        :summary, :info_gathered, :cvss_base_vector, :insight, :impact,
        :impact_level, :affected_software, :solution, :solution_type, :vuldetect
      ]
    end

    # This allows external callers (and specs) to check for implemented
    # properties
    def respond_to?(method, include_private=false)
      return true if supported_tags.include?(method.to_sym)
      super
    end

    # Newer OpenVAS/GVM reports (OMP v7+) no longer expose these as simple
    # <cve>/<bid> tags under <nvt>. Instead they list them inside
    # <nvt><refs><ref type="cve" id="..."/></refs></nvt>. We fall back to the
    # <refs> collection when the simple tag isn't present so both old and new
    # report formats keep working.
    def cve
      nvt_tag_text(:cve) || nvt_refs_of_type('cve')
    end

    def bid
      nvt_tag_text(:bid) || nvt_refs_of_type('bid')
    end

    def xref
      nvt_tag_text(:xref) || nvt_refs_excluding('cve', 'bid')
    end

    # <qod> (Quality of Detection) is only present in newer report formats.
    def qod
      tag = @xml.at_xpath('./qod/value')
      tag ? tag.text : nil
    end

    # This method is invoked by Ruby when a method that is not defined in this
    # instance is called.
    #
    # In our case we inspect the @method@ parameter and try to find the
    # attribute, simple descendent or collection that it maps to in the XML
    # tree.
    def method_missing(method, *args)

      # We could remove this check and return nil for any non-recognized tag.
      # The problem would be that it would make tricky to debug problems with
      # typos. For instance: <>.potr would return nil instead of raising an
      # exception
      unless supported_tags.include?(method)
        super
        return
      end

      # first we try the attributes: port, svc_name, protocol, severity,
      #   plugin_id, plugin_name, plugin_family
      # translations_table = {
      #   # @port           = xml.attributes["port"]
      #   # @svc_name       = xml.attributes["svc_name"]
      #   # @protocol       = xml.attributes["protocol"]
      #   # @severity       = xml.attributes["severity"]
      #   :plugin_id => 'pluginID',
      #   :plugin_name => 'pluginName',
      #   :plugin_family  => 'pluginFamily'
      # }
      # method_name = translations_table.fetch(method, method.to_s)
      # return @xml.attributes[method_name].value if @xml.attributes.key?(method_name)
      method_name = method.to_s


      # first we try the children tags: :threat, :description, :original_threat,
      # :notes, :overrides
      tag = @xml.at_xpath("./#{method_name}")
      if tag
        return tag.text
      end


      # nested tags: :name, :cvss_base, :risk_factor, :qod,
      tag = @xml.at_xpath("./nvt/#{method_name}")
      if tag
        return tag.text
      end

      # fields inside :description
      if description_fields.key?(method)
        return description_fields[method]
      end

      # newer report formats expose the solution type as an attribute of the
      # <solution> tag instead of (or in addition to) the solution_type= entry
      # inside :tags
      if method == :solution_type
        solution_tag = @xml.at_xpath('./nvt/solution')
        return solution_tag[:type] if solution_tag && solution_tag[:type].present?
      end

      # nothing found, the tag is valid but not present in this ReportItem
      return nil
    end

    private

    # Looks up a tag that is a direct child of <nvt>, e.g. <nvt><cve>...</cve></nvt>.
    # This is how older OpenVAS report formats expose :cve, :bid and :xref.
    def nvt_tag_text(method)
      tag = @xml.at_xpath("./nvt/#{method}")
      tag ? tag.text : nil
    end

    # Collects the ids of <nvt><refs><ref type="..." id="..."/></refs></nvt>
    # entries matching the given type (e.g. 'cve', 'bid').
    def nvt_refs_of_type(type)
      refs = @xml.xpath("./nvt/refs/ref[@type='#{type}']").map { |ref| ref[:id] }
      refs.empty? ? nil : refs.join(', ')
    end

    # Collects the remaining <nvt><refs><ref/></refs></nvt> entries (e.g.
    # 'url', 'dfn-cert', 'cert-bund'), formatted the same way the legacy
    # <xref> tag used to (e.g. "URL:https://...").
    def nvt_refs_excluding(*types)
      refs = @xml.xpath('./nvt/refs/ref').reject { |ref| types.include?(ref[:type]) }
      return nil if refs.empty?
      refs.map { |ref| "#{ref[:type].to_s.upcase}:#{ref[:id]}" }.join(', ')
    end

    # This method parses the <description> tag of the <result> entry and
    # extracts the available fields, in a similar way to what Note#fields
    # does.
    def description_fields
      if @description_fields.nil?
        delimiters = {
          'Affected Software/OS:' => :affected_software,
          'Impact:' => :impact,
          'Impact Level:' => :impact_level,
          'Information that was gathered:' => :info_gathered,
          'Solution:' => :solution,
          'Summary:' => :summary,
          'Vulnerability Insight:' => :insight
        }

        @description_fields = {}
        current_field = nil
        buffer = ''
        clean_line = nil

        @xml.at_xpath('./description').text().each_line do |line|
          clean_line = line.lstrip
          if clean_line.empty?
            buffer << "\n"
            next
          end

          # For some reason Impact Level: is followed by the content instead of a new
          # line like the other fields
          if clean_line =~ /Impact Level: (.*)/
            @description_fields[:impact_level] = $1

            # we terminate the previous field and unassign :current_field
            if current_field
              @description_fields[delimiters[current_field]] = buffer
              current_field = nil
              buffer = ''
            end
            next
          end

          if delimiters.key?(clean_line.rstrip)
            if current_field
              # we need the conditional for the 1st iteration
              @description_fields[delimiters[current_field]] = buffer
            end
            current_field = clean_line.rstrip
            buffer = ''
            next
          end

          buffer << clean_line
        end
        # wrap up the last field whose contents are already in the buffer.
        @description_fields[delimiters[current_field]] = buffer
      end

      @description_fields
    end
  end
end


require 'openvas/v6/result'
require 'openvas/v7/result'