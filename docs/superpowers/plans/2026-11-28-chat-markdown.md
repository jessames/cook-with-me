# Chat Markdown Formatting Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render Cooking Cat (assistant) chat replies as sanitized GFM markdown and prompt the model to write short markdown.

**Architecture:** A `render_markdown` helper converts text to HTML with Kramdown's GFM parser and passes it through Rails `sanitize`. The assistant branch of `_message.html.erb` uses it, so both the page render and the Turbo Stream append get formatted output. The system prompt asks for scannable markdown.

**Tech Stack:** Rails 8.1, Kramdown + kramdown-parser-gfm, Minitest, Sprockets SCSS.

**Spec:** `docs/superpowers/specs/2026-11-28-chat-markdown-design.md`

## Global Constraints

- Never output model text with `raw`/`html_safe` without `sanitize`; `bin/brakeman --quiet --no-pager` must stay clean.
- User messages stay plain text (no markdown rendering).
- No `rouge` / syntax highlighting.
- Bubble design (`.chat-user-message`, `.chat-assistant-message` colors/shape) unchanged.
- `bin/rubocop` must pass (max line length 120).

## Review Focus

- `nil` or empty assistant content (e.g. a failed LLM call stored blank) → renders nothing, no exception.
- Raw HTML in a reply (`<script>`, `onclick=` attributes, `javascript:` links) → stripped; text survives.
- Plain text with no markdown (older stored replies) → a single `<p>`, same as before but wrapped.
- Single newlines inside a paragraph (GFM hard wraps) → shown as line breaks, not merged into one line.
- Last paragraph/list in the bubble → no extra bottom gap inside the green bubble.

---

### Task 1: `render_markdown` helper

**Files:**
- Modify: `Gemfile` (add after `gem "ruby_llm"`)
- Modify: `app/helpers/application_helper.rb`
- Create: `test/helpers/application_helper_test.rb`

**Interfaces:**
- Produces: `ApplicationHelper#render_markdown(text) -> ActiveSupport::SafeBuffer` (html_safe, sanitized HTML; `""` for nil/blank).

- [ ] **Step 1: Add gems and install**

Add `gem "kramdown"` and `gem "kramdown-parser-gfm"` to `Gemfile`. Run: `bundle install` → Expected: "Bundle complete!" and both gems in `Gemfile.lock`.

- [ ] **Step 2: Write the failing test** (`class ApplicationHelperTest < ActionView::TestCase`)

```ruby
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
```

- [ ] **Step 3: Run test to verify it fails**

Run: `bin/rails test test/helpers/application_helper_test.rb` → Expected: FAIL, `NoMethodError: undefined method 'render_markdown'`.

- [ ] **Step 4: Implement `render_markdown(text)`**

Return `"".html_safe` if `text.blank?`; otherwise `sanitize(Kramdown::Document.new(text, input: "GFM").to_html)`. GFM's default `hard_wrap: true` gives the `<br>` behavior; rely on Rails' default sanitize safe-list.

- [ ] **Step 5: Run test to verify it passes**

Run: `bin/rails test test/helpers/application_helper_test.rb` → Expected: 6 runs, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add Gemfile Gemfile.lock app/helpers/application_helper.rb test/helpers/application_helper_test.rb
git commit -m "Add sanitized render_markdown helper"
```

### Task 2: Render assistant replies as markdown, with spacing CSS

**Files:**
- Modify: `app/views/messages/_message.html.erb` (assistant branch, the `<div class="mt-2">` body)
- Modify: `app/assets/stylesheets/application.scss` (next to `.chat-assistant-message`, ~line 1037)
- Test: `test/helpers/application_helper_test.rb` (partial render test lives here as a view test)

**Interfaces:**
- Consumes: `render_markdown(text)` from Task 1.

- [ ] **Step 1: Write the failing test** (in `ApplicationHelperTest`; build unsaved `Message.new(role:, content:)`)

```ruby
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bin/rails test test/helpers/application_helper_test.rb` → Expected: FAIL on the assistant test (no `<li>`).

- [ ] **Step 3: Update the partial**

Replace the assistant body with `<div class="mt-2 chat-markdown"><%= render_markdown(message.content) %></div>`. Leave the user branch as `<%= message.content %>`.

- [ ] **Step 4: Add `.chat-markdown` styles**

Under `.chat-assistant-message`: `> :last-child { margin-bottom: 0; }`; `p, ul, ol { margin-bottom: 0.5rem; }`; `ul, ol { padding-left: 1.25rem; }`; `li + li { margin-top: 0.15rem; }`. Exact values are the builder's call.

- [ ] **Step 5: Run tests to verify they pass**

Run: `bin/rails test test/helpers/application_helper_test.rb` → Expected: 8 runs, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/views/messages/_message.html.erb app/assets/stylesheets/application.scss test/helpers/application_helper_test.rb
git commit -m "Render Cooking Cat replies as markdown"
```

### Task 3: Ask the model for short markdown

**Files:**
- Modify: `app/controllers/messages_controller.rb` (`SYSTEM_PROMPT`)

**Interfaces:** none.

- [ ] **Step 1: Append formatting guidance to `SYSTEM_PROMPT`**

Add a paragraph: format replies in Markdown; keep paragraphs to 1–3 sentences; use bullet lists for options/substitutions and numbered lists for sequential steps; bold key quantities, times and temperatures; do not use headings or tables.

- [ ] **Step 2: Verify**

Run: `bin/rails test && bin/rubocop && bin/brakeman --quiet --no-pager` → Expected: 0 failures, no offenses, no warnings.

- [ ] **Step 3: Manual check**

Run `bin/dev`, open a cook session step, ask "what can I use instead of butter?" → reply shows a bulleted list in the green bubble with no trailing gap.

- [ ] **Step 4: Commit**

```bash
git add app/controllers/messages_controller.rb
git commit -m "Ask Cooking Cat for short markdown replies"
```
