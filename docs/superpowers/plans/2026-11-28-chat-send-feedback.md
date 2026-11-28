# Chat Send Feedback and Auto-scroll Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show a sent chat message immediately with a thinking bubble and busy send button, handle send failures, and auto-scroll the chat.

**Architecture:** One Stimulus controller, `chat`, on the chat panel inside the `cook_chat_frame` Turbo frame. It reacts to Turbo form events to add and remove temporary bubbles cloned from a server-rendered `<template>`, and watches the message list with a `MutationObserver` to swap them for the real reply. The button's busy look is pure CSS on `:disabled`, which Turbo already sets.

**Tech Stack:** Rails 8.1, Turbo (turbo-rails 2.0.23), Stimulus via importmap, Bootstrap 5, Capybara + headless Chrome.

**Spec:** `docs/superpowers/specs/2026-11-28-chat-send-feedback-design.md`

## Global Constraints

- No streaming, background jobs, server or database changes (no controller, model, route edits).
- The temporary user message is inserted with `textContent`, never as HTML.
- No duplicate user message once the real one arrives.
- Thinking bubble copy: `Cooking Cat is thinking…`. Failure copy: `Couldn't send your message. Please try again.`
- Reuse `.chat-user-message` / `.chat-assistant-message` bubble styles.
- No Node build; JavaScript is a Stimulus controller picked up by `eagerLoadControllersFrom`.

## Review Focus

- A message containing HTML (`<img src=x onerror=alert(1)>`) → appears literally in the temporary bubble.
- Retry after a failure → error note disappears, exactly one set of bubbles.
- Typing while waiting would be wiped when the form is replaced → input is read-only while sending.
- First-ever message → the "What can I help you with?" placeholder disappears, and returns if the send fails.
- Chat closed and reopened with a long history → opens at the newest message.

---

### Task 1: Pending state (message, thinking bubble, busy button)

**Files:**
- Create: `test/application_system_test_case.rb`, `test/system/cook_chat_test.rb`
- Create: `app/javascript/controllers/chat_controller.js`
- Modify: `app/views/messages/index.html.erb`, `_form.html.erb`, `_message.html.erb`
- Modify: `app/assets/stylesheets/application.scss` (near `.chat-send-button`)

**Interfaces:**
- Produces: Stimulus controller `chat` with targets `messages`, `emptyState`, `pendingTemplate`; actions `sending(event)` (`turbo:submit-start`) and `finished(event)` (`turbo:submit-end`).
- Produces: DOM hooks `[data-message-role="user|assistant"]` on each real message's outer div; `[data-chat-pending]` on each temporary bubble; `[data-chat-pending-text]` where the user's text goes.
- Produces: test helpers `open_chat`, `send_message(text)`, `with_fake_llm(reply: "Use oil.", error: nil, gate: nil) { }`.

- [ ] **Step 1: Write the test harness**

`ApplicationSystemTestCase < ActionDispatch::SystemTestCase`: requires `test_helper`, includes `Warden::Test::Helpers`, `driven_by :selenium, using: :headless_chrome, screen_size: [400, 800]`, `Warden.test_reset!` in teardown.

In `CookChatTest`, setup creates a user, recipe, instruction (`instruction_number: 1`) and cook session with `create!`, then `login_as @user`. `open_chat` visits `cook_session_instruction_path` and clicks "Ask Cooking Cat". `send_message` fills the field with placeholder "Ask Cooking Cat anything..." and clicks `.chat-send-button`.

Minitest 6 has no `stub`, so fake the LLM like this:

```ruby
FakeChat = Struct.new(:reply, :error, :gate) do
  def add_message(**) = nil
  def with_instructions(*) = self

  def ask(*)
    gate&.pop
    raise error if error

    Struct.new(:content).new(reply)
  end
end

def with_fake_llm(reply: "Use oil.", error: nil, gate: nil)
  original = RubyLLM.method(:chat)
  fake = FakeChat.new(reply, error, gate)
  RubyLLM.define_singleton_method(:chat) { |*, **| fake }
  yield
ensure
  gate&.push(true) # never leave the server thread blocked
  RubyLLM.define_singleton_method(:chat, original)
end
```

- [ ] **Step 2: Write the failing tests**

```ruby
test "shows the message and a thinking bubble while waiting" do
  gate = Queue.new
  with_fake_llm(gate: gate) do
    open_chat
    assert_text "What can I help you with?"
    send_message "can I use oil?"

    assert_selector "[data-chat-pending]", text: "can I use oil?"
    assert_selector "[data-chat-pending]", text: "Cooking Cat is thinking…"
    assert_no_text "What can I help you with?"
    assert_selector ".chat-send-button:disabled .chat-send-spinner", visible: true
    assert_selector "input#message_content[readonly]"

    find("input#message_content").send_keys(:enter)
    gate.push(true)

    assert_selector "[data-message-role='assistant']", text: "Use oil."
    assert_no_selector "[data-chat-pending]"
    assert_selector "[data-message-role='user']", count: 1
    assert_selector ".chat-send-button:not(:disabled)"
    assert_no_selector ".chat-send-spinner", visible: true
    assert_equal 2, Message.count
  end
end

test "temporary message is shown as text, not HTML" do
  gate = Queue.new
  with_fake_llm(gate: gate) do
    open_chat
    send_message "<img src=x onerror=alert(1)>"

    assert_selector "[data-chat-pending]", text: "<img src=x onerror=alert(1)>"
    assert_no_selector "[data-chat-pending] img"
    gate.push(true)
    assert_selector "[data-message-role='assistant']"
  end
end
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `bin/rails test test/system/cook_chat_test.rb` → Expected: both FAIL, no `[data-chat-pending]` found. A failure in setup or login is a harness bug; fix it first.

- [ ] **Step 4: Implement**

- `index.html.erb`: `data-controller="chat"` and `data-action="turbo:submit-start->chat#sending turbo:submit-end->chat#finished"` on the outer div; `data-chat-target="messages"` on `#messages`; `data-chat-target="emptyState"` on the placeholder. Add `<template data-chat-target="pendingTemplate">` (outside `#messages`) with a user bubble and an assistant bubble ("✨ Cooking Cat" / "Cooking Cat is thinking…"), each marked `data-chat-pending`.
- `_message.html.erb`: add `data-message-role` to both outer divs.
- `_form.html.erb`: add `<span class="spinner-border spinner-border-sm chat-send-spinner" aria-hidden="true"></span>` inside the button.
- SCSS: spinner hidden by default; under `.chat-send-button:disabled` show it, hide `.fa-paper-plane`, set `opacity: 0.55; cursor: wait;`.
- Controller: `sending` hides the empty state, clones the template, sets `[data-chat-pending-text]` via `textContent` from the form's `message[content]` input, appends to `messages`, sets that input `readOnly`. `finished` restores `readOnly = false`. The swap is observer-driven so there is never a frame showing both copies:

```javascript
// in connect(); disconnect() calls this.observer.disconnect()
this.observer = new MutationObserver((mutations) => {
  const reply = mutations.flatMap((m) => [...m.addedNodes])
    .find((node) => node.dataset?.messageRole === "assistant")
  if (reply) this.replyArrived(reply)
})
this.observer.observe(this.messagesTarget, { childList: true })
```

`replyArrived(reply)` removes all `[data-chat-pending]` elements inside `messages` (not the template's).

- [ ] **Step 5: Run tests to verify they pass**

Run: `bin/rails test test/system/cook_chat_test.rb` → Expected: 2 runs, 0 failures.

- [ ] **Step 6: Commit** — `git commit -m "Show sent chat message and thinking state while waiting"` (the files above).

### Task 2: Failed sends

**Files:**
- Modify: `app/javascript/controllers/chat_controller.js`, `app/views/messages/index.html.erb`
- Test: `test/system/cook_chat_test.rb`

**Interfaces:**
- Consumes: Task 1 controller, DOM hooks and test helpers.
- Produces: target `error`; action `responded(event)` (`turbo:before-fetch-response`).

- [ ] **Step 1: Write the failing tests**

```ruby
test "server error removes temporary bubbles and keeps the text for retry" do
  Capybara.raise_server_errors = false
  with_fake_llm(error: RuntimeError.new("llm down")) do
    open_chat
    send_message "help"

    assert_text "Couldn't send your message. Please try again."
    assert_no_selector "[data-chat-pending]"
    assert_text "What can I help you with?"
    assert_field "message_content", with: "help", readonly: false
    assert_selector ".chat-send-button:not(:disabled)"
  end

  with_fake_llm do
    find(".chat-send-button").click

    assert_selector "[data-message-role='assistant']", text: "Use oil."
    assert_no_text "Couldn't send your message"
    assert_selector "[data-message-role='user']", count: 1
    assert_no_selector "[data-chat-pending]"
  end
ensure
  Capybara.raise_server_errors = true
end

test "network failure shows the same note" do
  open_chat
  assert_field "message_content"
  page.execute_script("window.fetch = () => Promise.reject(new TypeError('offline'))")
  send_message "help"

  assert_text "Couldn't send your message. Please try again."
  assert_no_selector "[data-chat-pending]"
  assert_field "message_content", with: "help"
end
```

(The retry's "count: 1" is about what is on screen; the spec's known limitation means the database holds two.)

- [ ] **Step 2: Run to verify failure** — `bin/rails test test/system/cook_chat_test.rb` → Expected: the 2 new tests FAIL (no error note; the server-error case may show "Content missing").

- [ ] **Step 3: Implement**

- View: `data-chat-target="error"` element with class `d-none text-danger small mb-2`, `role="alert"`, the failure copy, placed in `#new_message_container`'s parent just above it (so the Turbo Stream update doesn't remove it). Add `turbo:before-fetch-response->chat#responded` to the data-action.
- `responded(event)`: if `!event.detail.fetchResponse.succeeded`, `event.preventDefault()` — this stops Turbo replacing the frame with the error page; `submit-end` still fires with `success: false`. Only act on events whose target is the form (the frame's own load also fires this event).
- `finished(event)`: when `!event.detail.success`, remove pending bubbles, show the empty state again if there are no `[data-message-role]` elements, unhide `error`. `sending` hides `error`.

- [ ] **Step 4: Run to verify pass** — same command → Expected: 4 runs, 0 failures.

- [ ] **Step 5: Commit** — `git commit -m "Handle failed chat sends"`.

### Task 3: Pinned input and auto-scroll

**Files:**
- Modify: `app/javascript/controllers/chat_controller.js`, `app/views/messages/index.html.erb`, `app/assets/stylesheets/application.scss`
- Test: `test/system/cook_chat_test.rb`

**Interfaces:**
- Consumes: `sending`, `replyArrived(reply)`.
- Produces: `scrollToBottom()`.

Today the `turbo-frame` has no height, so the whole modal body scrolls and `#messages` never does. Make `#messages` the only scroll area so the input stays in view.

- [ ] **Step 1: Write the failing tests**

Helpers: `seed_history(count = 12)` creates alternating user/assistant messages on `@instruction`, each `"message #{i}\n\nmore text"`. `distance_from_bottom` evaluates `scrollHeight - scrollTop - clientHeight` on `#messages`. `assert_eventually { }` retries the block for up to `Capybara.default_max_wait_time`.

```ruby
test "opens at the newest message, including after reopening" do
  seed_history
  open_chat
  assert_text "message 11"
  assert_eventually { distance_from_bottom < 2 }
  assert page.evaluate_script("document.querySelector('#messages').scrollHeight > document.querySelector('#messages').clientHeight")

  page.execute_script("document.querySelector('#messages').scrollTop = 0")
  find("#cookChatModal .btn-close").click
  assert_no_selector "#cookChatModal.show"
  click_button "Ask Cooking Cat"
  assert_eventually { distance_from_bottom < 2 }
end

test "scrolls to the bottom on send, then to the start of a long reply" do
  seed_history
  gate = Queue.new
  reply = (1..60).map { |i| "- step #{i}" }.join("\n")
  with_fake_llm(reply: reply, gate: gate) do
    open_chat
    assert_text "message 11"
    page.execute_script("document.querySelector('#messages').scrollTop = 0")
    send_message "all the steps?"

    assert_selector "[data-chat-pending]", count: 2
    assert_eventually { distance_from_bottom < 2 }
    gate.push(true)

    assert_text "step 60"
    assert_eventually do
      page.evaluate_script(<<~JS).abs < 30
        (() => { const list = document.querySelector('#messages')
          const all = list.querySelectorAll("[data-message-role='assistant']")
          return all[all.length - 1].getBoundingClientRect().top - list.getBoundingClientRect().top })()
      JS
    end
    assert_selector ".chat-send-button", visible: true
  end
end
```

- [ ] **Step 2: Run to verify failure** — Expected: the 2 new tests FAIL.

- [ ] **Step 3: Implement**

- CSS: `.modal-body > turbo-frame#cook_chat_frame { display: block; height: 100%; }`; give the panel div class `chat-panel` and drop its inline `min-height: 70vh`; `#messages` gets `min-height: 0`.
- `scrollToBottom()` sets `messagesTarget.scrollTop = messagesTarget.scrollHeight`. Call it in `connect()`, at the end of `sending`, and from `shown.bs.modal@document->chat#scrollToBottom` (a hidden modal has no height).
- `replyArrived(reply)`: after removing pending bubbles, add `reply.getBoundingClientRect().top - messagesTarget.getBoundingClientRect().top` to `messagesTarget.scrollTop`.

- [ ] **Step 4: Run to verify pass** — `bin/rails test test/system/cook_chat_test.rb` → Expected: 6 runs, 0 failures. Then `bin/rails test` → 0 failures.

- [ ] **Step 5: Commit** — `git commit -m "Auto-scroll the chat and keep the input in view"`.
