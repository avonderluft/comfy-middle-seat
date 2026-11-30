# frozen_string_literal: true

require_relative '../../../../test_helper'

class Comfy::Admin::Cms::SnippetsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @site     = comfy_cms_sites(:default)
    @snippet  = comfy_cms_snippets(:default)
  end

  def test_get_index
    @site.snippets.create!(identifier: 'other')

    r :get, comfy_admin_cms_site_snippets_path(site_id: @site)
    assert_response :success
    assert assigns(:snippets)
    assert_template :index
  end

  def test_index_groups_unique_direct_sources_below_snippet_label_and_identifier
    layout = comfy_cms_layouts(:default)
    other_layout = comfy_cms_layouts(:nested)
    page = comfy_cms_pages(:default)
    other_snippet = comfy_cms_snippets(:markdown)
    tag = "{{cms:snippet #{@snippet.identifier}}}"
    layout.update_column(:content, tag * 2)
    other_layout.update_column(:content, tag)
    other_snippet.update_column(:content, "{{ cms:snippet '#{@snippet.identifier}' }}")
    @snippet.update_column(:content, tag)
    page.update_column(:is_published, false)
    comfy_cms_fragments(:default).update_column(:content, tag * 2)
    comfy_cms_fragments(:translation).update_column(:content, tag)
    page.fragments.create!(identifier: 'second_field', content: tag)

    r :get, comfy_admin_cms_site_snippets_path(@site)

    assert_response :success
    assert_select "li[data-id='#{@snippet.id}'] .item-title", count: 1 do
      assert_select 'a + span.item-meta', text: @snippet.identifier, count: 1
    end
    assert_select "li[data-id='#{@snippet.id}'] .item-title + small.snippet-usage.d-block", count: 1 do
      assert_select '.snippet-usage-group[data-source-type=layout]', count: 1, text: "Layouts: #{layout.identifier}, #{other_layout.identifier}" do
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_layout_path(@site, layout), text: layout.identifier, count: 1
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_layout_path(@site, other_layout), text: other_layout.identifier, count: 1
      end
      assert_select '.snippet-usage-group[data-source-type=page]', count: 1, text: "Pages: #{page.id}" do
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_page_path(@site, page), text: page.id.to_s, count: 1
      end
      assert_select '.snippet-usage-group[data-source-type=snippet]', count: 1, text: "Snippets: #{other_snippet.identifier}" do
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_snippet_path(@site, other_snippet), text: other_snippet.identifier, count: 1
      end
      assert_select 'a', count: 4
    end
    assert_select 'li.snippet-unused', count: 1
    assert_select "li.snippet-unused[data-id='#{other_snippet.id}'] .sr-only", text: 'No references found.'
    assert_select "li[data-id='#{other_snippet.id}'] .snippet-usage", count: 0
  end

  def test_index_displays_the_page_slug_for_a_translation_reference
    page = comfy_cms_pages(:child)
    page.update_column(:slug, CGI.escape('café'))
    comfy_cms_translations(:default).update_column(:page_id, page.id)
    comfy_cms_fragments(:translation).update_column(:content, "{{cms:snippet #{@snippet.identifier}}}")

    r :get, comfy_admin_cms_site_snippets_path(@site)

    assert_response :success
    assert_select '.snippet-usage-group[data-source-type=page]', count: 1, text: 'Pages: café' do
      assert_select 'a[href=?]', edit_comfy_admin_cms_site_page_path(@site, page), text: 'café', count: 1
    end
  end

  def test_index_does_not_mark_snippets_unused_when_scan_is_incomplete
    comfy_cms_layouts(:default).update_column(:content, '{{cms:comment}}unclosed')

    r :get, comfy_admin_cms_site_snippets_path(@site)

    assert_response :success
    assert_select 'p', text: 'Snippet usage may be incomplete.'
    assert_select 'li.snippet-unused', count: 0
  end

  def test_filtered_index_also_lists_references_from_snippets_outside_the_filter
    category = @site.categories.create!(label: 'Usage', categorized_type: 'Comfy::Cms::Snippet')
    category.categorizations.create!(categorized: @snippet)
    other_snippet = comfy_cms_snippets(:markdown)
    other_snippet.update_column(:content, "{{cms:snippet #{@snippet.identifier}}}")

    r :get, comfy_admin_cms_site_snippets_path(@site), params: { categories: category.label }

    assert_response :success
    assert_select "li[data-id='#{other_snippet.id}']", count: 0
    assert_select '.item-content .item-categories .badge', text: category.label, count: 1
    assert_select '.snippet-usage-group', count: 1, text: "Snippets: #{other_snippet.identifier}" do
      assert_select 'a[href=?]', edit_comfy_admin_cms_site_snippet_path(@site, other_snippet), count: 1
    end
  end

  def test_get_index_with_no_snippets
    Comfy::Cms::Snippet.delete_all
    r :get, comfy_admin_cms_site_snippets_path(site_id: @site)
    assert_response :redirect
    assert_redirected_to action: :new
  end

  def test_get_index_with_category
    category = @site.categories.create!(
      label: 'Test Category',
      categorized_type: 'Comfy::Cms::Snippet'
    )
    category.categorizations.create!(categorized: @snippet)

    r :get, comfy_admin_cms_site_snippets_path(site_id: @site), params: { categories: category.label }
    assert_response :success
    assert assigns(:snippets)
    assert_equal 1, assigns(:snippets).count
    assert assigns(:snippets).first.categories.member? category
  end

  def test_get_index_with_category_invalid
    r :get, comfy_admin_cms_site_snippets_path(site_id: @site), params: { categories: 'invalid' }
    assert_response :success
    assert assigns(:snippets)
    assert_equal 0, assigns(:snippets).count
  end

  def test_get_new
    r :get, new_comfy_admin_cms_site_snippet_path(site_id: @site)
    assert_response :success
    assert assigns(:snippet)
    assert_template :new
    assert_select "form[action='/admin/sites/#{@site.id}/snippets']"
  end

  def test_get_edit
    r :get, edit_comfy_admin_cms_site_snippet_path(site_id: @site, id: @snippet)
    assert_response :success
    assert assigns(:snippet)
    assert_template :edit
    assert_select "form[action='/admin/sites/#{@site.id}/snippets/#{@snippet.id}']"
  end

  def test_edit_links_to_each_direct_source_including_translation_only_page_use
    tag = "{{cms:snippet #{@snippet.identifier}}}"
    layout = comfy_cms_layouts(:default)
    page = comfy_cms_pages(:default)
    other_snippet = comfy_cms_snippets(:markdown)
    layout.update_column(:content, tag)
    other_snippet.update_column(:content, tag)
    comfy_cms_fragments(:translation).update_column(:content, tag)

    r :get, edit_comfy_admin_cms_site_snippet_path(@site, @snippet)

    assert_response :success
    assert_select '.page-header .snippet-usage', count: 1 do
      assert_select '.snippet-usage-group[data-source-type=layout]', text: "Layouts: #{layout.identifier}", count: 1 do
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_layout_path(@site, layout), text: layout.identifier, count: 1
      end
      assert_select '.snippet-usage-group[data-source-type=page]', text: "Pages: #{page.id}", count: 1 do
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_page_path(@site, page), text: page.id.to_s, count: 1
      end
      assert_select '.snippet-usage-group[data-source-type=snippet]', text: "Snippets: #{other_snippet.identifier}", count: 1 do
        assert_select 'a[href=?]', edit_comfy_admin_cms_site_snippet_path(@site, other_snippet), text: other_snippet.identifier, count: 1
      end
      assert_select 'a', count: 3
    end
  end

  def test_edit_ignores_comments_other_sites_and_different_identifiers
    tag = "{{cms:snippet #{@snippet.identifier}}}"
    foreign_site = Comfy::Cms::Site.create!(identifier: 'foreign', hostname: 'foreign.example.com')
    foreign_site.layouts.create!(identifier: 'foreign', content: tag)
    foreign_site.snippets.create!(identifier: @snippet.identifier, content: tag)
    foreign_page = foreign_site.pages.create!(label: 'Foreign', layout: foreign_site.layouts.first)
    foreign_page.fragments.create!(identifier: 'content', content: tag)
    comfy_cms_layouts(:default).update_column(:content, <<~CONTENT)
      {{cms:comment}}#{tag}{{cms:endcomment}}
      {{cms:comment "#{tag}"}}
      {{cms:snippet #{@snippet.identifier}-other}}
    CONTENT

    r :get, edit_comfy_admin_cms_site_snippet_path(@site, @snippet)

    assert_response :success
    assert_select '.snippet-usage', text: 'No references found.'
    assert_select '.snippet-usage-group', count: 0
  end

  def test_edit_shows_valid_sources_even_when_a_reference_cannot_be_parsed
    layout = comfy_cms_layouts(:default)
    layout.update_column(:content, "{{cms:snippet bad, [}}{{cms:snippet #{@snippet.identifier}}}")
    comfy_cms_snippets(:markdown).update_column(:content, '{{cms:comment}}unclosed')

    r :get, edit_comfy_admin_cms_site_snippet_path(@site, @snippet)

    assert_response :success
    assert_select 'p', text: 'Snippet usage may be incomplete.'
    assert_select '.snippet-usage a[href=?]', edit_comfy_admin_cms_site_layout_path(@site, layout), count: 1
  end

  def test_get_edit_with_params
    r :get, edit_comfy_admin_cms_site_snippet_path(site_id: @site, id: @snippet), params: { snippet: {
      label: 'New Label'
    } }
    assert_response :success
    assert assigns(:snippet)
    assert_equal 'New Label', assigns(:snippet).label
  end

  def test_get_edit_failure
    r :get, edit_comfy_admin_cms_site_snippet_path(site_id: @site, id: 'invalid')
    assert_response :redirect
    assert_redirected_to action: :index
    assert_equal 'Snippet not found', flash[:danger]
  end

  def test_create
    assert_difference 'Comfy::Cms::Snippet.count' do
      r :post, comfy_admin_cms_site_snippets_path(site_id: @site), params: { snippet: {
        label: 'Test Snippet',
        identifier: 'test-snippet',
        content: 'Test Content'
      } }
      assert_response :redirect
      snippet = Comfy::Cms::Snippet.last
      assert_equal @site, snippet.site
      assert_redirected_to action: :edit, id: snippet
      assert_equal 'Snippet created', flash[:success]
    end
  end

  def test_creation_failure
    assert_no_difference 'Comfy::Cms::Snippet.count' do
      r :post, comfy_admin_cms_site_snippets_path(site_id: @site), params: { snippet: {} }
      assert_response :success
      assert_template :new
      assert_equal 'Failed to create snippet', flash[:danger]
    end
  end

  def test_update
    r :put, comfy_admin_cms_site_snippet_path(site_id: @site, id: @snippet), params: { snippet: {
      label: 'New-Snippet',
      content: 'New Content'
    } }
    assert_response :redirect
    assert_redirected_to action: :edit, site_id: @site, id: @snippet
    assert_equal 'Snippet updated', flash[:success]
    @snippet.reload
    assert_equal 'New-Snippet', @snippet.label
    assert_equal 'New Content', @snippet.content
  end

  def test_update_does_not_reassign_site
    foreign_site = Comfy::Cms::Site.create!(identifier: 'foreign', hostname: 'foreign.example.com')

    r :put, comfy_admin_cms_site_snippet_path(site_id: @site, id: @snippet), params: { snippet: {
      label: 'Updated Snippet',
      site_id: foreign_site.id
    } }

    assert_response :redirect
    assert_equal @site, @snippet.reload.site
  end

  def test_update_failure
    layout = comfy_cms_layouts(:default)
    layout.update_column(:content, "{{cms:snippet #{@snippet.identifier}}}")

    r :put, comfy_admin_cms_site_snippet_path(site_id: @site, id: @snippet), params: { snippet: {
      identifier: ''
    } }
    assert_response :success
    assert_template :edit
    assert_select '.snippet-usage a[href=?]', edit_comfy_admin_cms_site_layout_path(@site, layout), count: 1
    @snippet.reload
    assert_not_equal '', @snippet.identifier
    assert_equal 'Failed to update snippet', flash[:danger]
  end

  def test_destroy
    assert_difference 'Comfy::Cms::Snippet.count', -1 do
      r :delete, comfy_admin_cms_site_snippet_path(site_id: @site, id: @snippet)
      assert_response :redirect
      assert_redirected_to action: :index
      assert_equal 'Snippet deleted', flash[:success]
    end
  end

  def test_reorder_does_not_update_snippet_from_another_site
    foreign_site = Comfy::Cms::Site.create!(identifier: 'foreign', hostname: 'foreign.example.com')
    foreign_snippet = foreign_site.snippets.create!(identifier: 'foreign')
    foreign_snippet.update_column(:position, 10)

    r :put, reorder_comfy_admin_cms_site_snippets_path(site_id: @site), params: { order: [foreign_snippet.id] }

    assert_response :success
    assert_equal 10, foreign_snippet.reload.position
  end

  def test_reorder
    snippet_one = @snippet
    snippet_two = @site.snippets.create!(
      label: 'test',
      identifier: 'test'
    )
    assert_equal 0, snippet_one.position
    assert_equal 2, snippet_two.position

    r :put, reorder_comfy_admin_cms_site_snippets_path(site_id: @site), params: {
      order: [snippet_two.id, snippet_one.id]
    }
    assert_response :success
    snippet_one.reload
    snippet_two.reload

    assert_equal 1, snippet_one.position
    assert_equal 0, snippet_two.position
  end
end
