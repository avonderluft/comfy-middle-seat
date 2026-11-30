# frozen_string_literal: true

require_relative '../test_helper'

class SnippetsFrontendTest < ApplicationSystemTestCase
  setup do
    @site = comfy_cms_sites(:default)
  end

  def test_follow_snippet_usage_to_layout_editor
    snippet = comfy_cms_snippets(:default)
    layout = comfy_cms_layouts(:default)
    layout.update_column(:content, "{{cms:snippet #{snippet.identifier}}}")

    visit_p comfy_admin_cms_site_snippets_path(@site)
    within "li[data-id='#{snippet.id}'] .item-content" do
      assert_selector 'small.snippet-usage', text: "Layouts: #{layout.identifier}"
      click_link snippet.label
    end

    assert_current_path edit_comfy_admin_cms_site_snippet_path(@site, snippet)
    within 'small.snippet-usage' do
      assert_text "Layouts: #{layout.identifier}"
      click_link layout.identifier
    end
    assert_current_path edit_comfy_admin_cms_site_layout_path(@site, layout)
  end

  def test_new_identifier
    visit_p new_comfy_admin_cms_site_snippet_path(@site)
    fill_in 'Label', with: 'Test Snippet'
    assert_equal 'test-snippet', find_field('Identifier').value
  end
end
