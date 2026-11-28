require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "renders bullet lists" do
    html = render_markdown("- onions\n- garlic")
    assert_includes html, "<ul>"
    assert_includes html, "<li>onions</li>"
  end

  test "splits paragraphs and bolds text" do
    html = render_markdown("First **5 minutes**.\n\nThen stir.")
    assert_equal 2, html.scan("<p>").size
    assert_includes html, "<strong>5 minutes</strong>"
  end

  test "keeps single newlines as line breaks" do
    assert_includes render_markdown("line one\nline two"), "<br"
  end

  test "strips dangerous html" do
    html = render_markdown("Hi <script>alert(1)</script> [x](javascript:alert(1)) <b onclick=\"x()\">ok</b>")
    assert_not_includes html, "<script"
    assert_not_includes html, "javascript:"
    assert_not_includes html, "onclick"
    assert_includes html, "ok"
  end

  test "handles nil and blank" do
    assert_equal "", render_markdown(nil)
    assert_equal "", render_markdown("")
  end

  test "returns html_safe output" do
    assert_predicate render_markdown("hi"), :html_safe?
  end

  test "assistant message partial renders markdown" do
    render partial: "messages/message", locals: { message: Message.new(role: "assistant", content: "- salt") }
    assert_includes rendered, "<li>salt</li>"
    assert_includes rendered, "chat-markdown"
  end

  test "user message partial stays plain text" do
    render partial: "messages/message", locals: { message: Message.new(role: "user", content: "- salt") }
    assert_not_includes rendered, "<li>"
    assert_includes rendered, "- salt"
  end
end
