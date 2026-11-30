# frozen_string_literal: true

require 'cgi'

# List the saved records that directly reference each requested snippet.
class ComfyMiddleSeat::Content::SnippetUsage
  def initialize(site:, snippets:)
    @site = site
    @snippet_ids = snippets.to_h { |snippet| [snippet.identifier_in_database, snippet.id] }
  end

  def call
    return { sources_by_id: {}, complete: true } if @snippet_ids.empty?

    report = ComfyMiddleSeat::Content::TagUsage.new(sites: [@site], kinds: ['snippet']).call
    entries = report[:entries].select { |entry| @snippet_ids.key?(entry[:name]) }
    records = referenced_records(entries)
    sources_by_id = entries.to_h do |entry|
      snippet_id = @snippet_ids.fetch(entry[:name])
      keys = entry[:sources].map { |source| record_key(source) }.uniq
      sources = (keys - [['snippet', snippet_id]]).filter_map { |key| records[key] }
      [snippet_id, sources.sort_by { |source| [source[:type], source[:label].to_s.downcase, source[:id]] }]
    end
    { sources_by_id: sources_by_id, complete: report[:complete] }
  end

private

  def record_key(source)
    source[:type] == 'translation' ? ['page', source[:page_id]] : source.values_at(:type, :id)
  end

  def referenced_records(entries)
    keys = entries.flat_map { |entry| entry[:sources].map { |source| record_key(source) } }.uniq
    keys.group_by(&:first).each_with_object({}) do |(type, group), records|
      page = type == 'page'
      field = page ? :slug : :identifier
      @site.public_send("#{type}s").where(id: group.map(&:last)).pluck(:id, :label, field).each do |id, label, identifier|
        identifier = CGI.unescape(identifier.to_s) if page
        records[[type, id]] = { type: type, site_id: @site.id, id: id, label: label, identifier: identifier.presence || id.to_s }
      end
    end
  end
end
