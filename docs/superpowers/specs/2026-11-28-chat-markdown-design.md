# Markdown formatting for Cooking Cat replies — design

## Intent
Cooking Cat's replies in the step-view chat currently render as one block of plain text, and any markdown
the model writes (`-`, `**`, `1.`) shows up literally. Users are reading while cooking, so replies should
show real lists, separate paragraphs and emphasis. Approach suggested by the instructor: a `render_markdown`
helper using Kramdown.

## Goals
- Assistant messages render GFM markdown as HTML (lists, paragraphs, bold/italic, links).
- Replies come back consistently in short, scannable markdown.

## Non-goals
- Formatting user messages (they stay plain text; "2. what next?" should not become a list).
- Syntax highlighting (no code in a cooking chat, so no `rouge`).
- Changing the chat bubble design.

## Anti-goals
- Rendering model output with `raw`: Kramdown passes embedded HTML through, so `<script>` in a reply would
  execute, and Brakeman in `bin/ci` flags `raw`.

## Approaches
1. **Kramdown + `sanitize` in a helper (chosen).** Instructor's suggestion, made safe; server-side, works
   for both the initial render and the Turbo Stream append since both use `_message.html.erb`.
2. Kramdown + `raw` (instructor's literal example): rejected for the XSS/Brakeman reason above.
3. Client-side markdown (Stimulus + a JS library via importmap): extra JS and a flash of unformatted
   text, for no benefit over the server-side partial.

## Design
- Gemfile: add `kramdown` and `kramdown-parser-gfm`.
- `ApplicationHelper#render_markdown(text)`: `Kramdown::Document.new(text.to_s, input: "GFM").to_html`,
  wrapped in Rails `sanitize` (default safe-list keeps p, ul/ol/li, strong/em, a, br, headings, code).
- `app/views/messages/_message.html.erb`: assistant branch uses `render_markdown(message.content)`;
  user branch unchanged.
- CSS for `.chat-assistant-message` content: remove the trailing margin on the last child and tighten
  list/paragraph spacing.
- `MessagesController::SYSTEM_PROMPT`: ask for short markdown — bullets or numbered lists for steps and
  options, short paragraphs, bold for key quantities/times, no headings or tables.
- Test: `test/helpers/application_helper_test.rb` covering a list, paragraphs, and stripping `<script>`.

## Left to the builder
Exact CSS values and the precise prompt wording.
