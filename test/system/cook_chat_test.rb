require "application_system_test_case"

class CookChatTest < ApplicationSystemTestCase
  # Stands in for RubyLLM.chat so no OpenAI calls are made. Pass a Queue as
  # +gate+ to hold the reply until something is pushed to it.
  FakeChat = Struct.new(:reply, :error, :gate) do
    def add_message(**) = nil
    def with_instructions(*) = self

    def ask(*)
      gate&.pop
      raise error if error

      Struct.new(:content).new(reply)
    end
  end

  setup do
    @user = User.create!(email: "cook@example.com", password: "password123")
    recipe = Recipe.create!(name: "Pancakes")
    @instruction = recipe.instructions.create!(instruction_number: 1, instruction_content: "Melt the butter.")
    @cook_session = CookSession.create!(user: @user, recipe: recipe)
    login_as @user
  end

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

  test "opens at the newest message, including after reopening" do
    seed_history
    open_chat
    assert_text "message 11"
    assert_eventually { distance_from_bottom < 2 }
    assert page.evaluate_script(<<~JS)
      document.querySelector('#messages').scrollHeight > document.querySelector('#messages').clientHeight
    JS

    page.execute_script("document.querySelector('#messages').scrollTop = 0")
    close_chat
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

  test "going back after leaving mid-send does not leave the chat stuck" do
    @cook_session.recipe.instructions.create!(instruction_number: 2, instruction_content: "Pour the batter.")
    gate = Queue.new
    with_fake_llm(gate: gate) do
      open_chat
      send_message "hi"
      assert_selector "[data-chat-pending]", count: 2

      close_chat
      click_link "Next Step →"
      assert_text "Pour the batter."
      go_back
      assert_text "Melt the butter."
      click_button "Ask Cooking Cat"

      assert_selector "#cookChatModal.show .chat-send-button:not(:disabled)"
      assert_field "message_content", readonly: false
      assert_no_selector "[data-chat-pending]"
    end
  end

  test "sending while signed out keeps the chat and shows the note" do
    open_chat
    assert_field "message_content"
    page.driver.browser.manage.delete_all_cookies
    send_message "help"

    assert_text "Couldn't send your message. Please try again."
    assert_field "message_content", with: "help", readonly: false
    assert_no_selector "[data-chat-pending]"
    assert_no_text "Content missing"
  end

  private

  def seed_history(count = 12)
    count.times do |i|
      Message.create!(cook_session: @cook_session, instruction: @instruction,
                      role: i.even? ? "user" : "assistant", content: "message #{i}\n\nmore text")
    end
  end

  def distance_from_bottom
    page.evaluate_script(<<~JS)
      (() => { const list = document.querySelector('#messages')
        return list.scrollHeight - list.scrollTop - list.clientHeight })()
    JS
  end

  def assert_eventually
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + Capybara.default_max_wait_time
    until (result = yield)
      break if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.05
    end
    assert result, "condition was never met"
  end

  def open_chat
    visit cook_session_instruction_path(@cook_session, @instruction)
    click_button "Ask Cooking Cat"
  end

  # Bootstrap ignores a close click while the modal is still fading in, so retry
  def close_chat
    assert_eventually do
      find("#cookChatModal .btn-close").click if page.has_css?("#cookChatModal.show", wait: 0)
      page.has_no_css?("#cookChatModal.show", wait: 0.5)
    end
  end

  def send_message(text)
    fill_in placeholder: "Ask Cooking Cat anything...", with: text
    find(".chat-send-button").click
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
end
