require "application_system_test_case"
require "support/chat_test_helpers"

class CookChatTest < ApplicationSystemTestCase
  include ChatTestHelpers

  setup do
    @user = User.create!(email: "cook@example.com", password: "password123")
    recipe = Recipe.create!(name: "Pancakes")
    @instruction = recipe.instructions.create!(instruction_number: 1, instruction_content: "Melt the butter.")
    @cook_session = CookSession.create!(user: @user, recipe: recipe)
    login_as @user
  end

  test "the message field grows as the cook types, scrolls at its limit and shrinks when they click out" do
    with_fake_llm do
      open_chat
      field = find("textarea#message_content")
      resting = field.native.size.height

      field.click
      field.send_keys("a" * 10)
      6.times { field.send_keys([:shift, :enter], "another line") }
      grown = field.native.size.height
      assert_operator grown, :>, resting
      assert field.evaluate_script("this.scrollHeight > this.clientHeight || this.style.overflowY == 'hidden'")

      10.times { field.send_keys([:shift, :enter], "more") }
      assert_operator field.native.size.height, :<=, 150
      assert_equal "auto", field.evaluate_script("getComputedStyle(this).overflowY")

      find(".chat-header").click
      assert_eventually { field.native.size.height == resting }
      assert_includes field.value, "another line"
    end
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
      assert_selector "textarea#message_content[readonly]"

      find("textarea#message_content").send_keys(:enter)
      gate.push(true)

      assert_selector "[data-message-role='assistant']", text: "Use oil."
      assert_no_selector "[data-chat-pending]"
      assert_selector "[data-message-role='user']", count: 1
      assert_field "message_content", readonly: false
      assert_equal 2, Message.count
    end
  end

  test "send does nothing while a reply is still on its way" do
    gate = Queue.new
    with_fake_llm(gate: gate) do
      open_chat
      send_message "first"
      assert_selector "[data-message-role='user']", text: "first"
      assert_selector "[data-chat-pending='thinking']"
      assert_field "message_content", with: "", readonly: true

      find(".chat-send-button").click
      find("textarea#message_content").send_keys(:enter)
      assert_no_text "Couldn't send your message", wait: 1
      assert_equal 2, Message.count

      gate.push(true)
      assert_selector "[data-streaming='false']", text: "Use oil."
      send_message "second"
      assert_selector "[data-message-role='user']", text: "second"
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
    with_failing_send do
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
      click_link "Next Step"
      assert_text "Pour the batter."
      go_back
      assert_text "Melt the butter."
      click_button "Ask Cooking Cat"

      # The reply is still being written, so the input stays locked until it arrives
      assert_selector "[data-streaming='true']"
      assert_field "message_content", readonly: true
      assert_no_selector "[data-chat-pending]"

      gate.push(true)
      assert_selector "[data-streaming='false']", text: "Use oil."
      assert_field "message_content", readonly: false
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

  def open_chat
    visit cook_session_instruction_path(@cook_session, @instruction)
    click_button "Ask Cooking Cat"
  end
end
