require "application_system_test_case"
require "support/chat_test_helpers"
require "support/voice_test_helpers"

class VoiceChatTest < ApplicationSystemTestCase
  include ChatTestHelpers
  include VoiceTestHelpers

  setup do
    user = User.create!(email: "cook@example.com", password: "password123")
    @egg = Ingredient.create!(name: "egg", role: "protein")
    @recipe = Recipe.create!(name: "Pancakes", image_url: "/icon.png", recommendation_eligible: true,
                             review_needed: false)
    @recipe.measurements.create!(ingredient: @egg, measure_value: "1")
    @instruction = @recipe.instructions.create!(instruction_number: 1, instruction_content: "Melt the butter.")
    @cook_session = CookSession.create!(user:, recipe: @recipe)
    login_as user
  end

  RECORDING = "Recording… tap the stop button when you're done.".freeze
  TRANSCRIBING = "Turning your words into text…".freeze
  NOTE = "Voice is sent to OpenAI to turn into text. Cook With Me doesn't save recordings.".freeze

  test "the mic button turns into a stop button while recording" do
    open_voice_chat
    assert_selector "button[aria-label='Start recording'] i.fa-microphone"
    start_recording
    assert_selector "button[aria-label='Stop recording'] i.fa-stop"
    assert_no_selector "button[aria-label='Stop recording'] i.fa-microphone"

    with_fake_transcription("hello") do
      stop_recording
      assert_field "message_content", with: "hello"
    end
    assert_selector "button[aria-label='Start recording'] i.fa-microphone"
  end

  test "the status says what is happening, then clears" do
    open_voice_chat
    gate = Queue.new
    with_fake_transcription("hello", gate:) do
      start_recording
      assert_selector "[role='status']:not(.is-error)", text: RECORDING
      stop_recording
      assert_selector "[role='status']:not(.is-error)", text: TRANSCRIBING
      assert_no_text RECORDING
      gate.push(true)

      assert_field "message_content", with: "hello"
      assert_no_text TRANSCRIBING
    end
  end

  test "closing the chat while recording clears the recording message" do
    open_voice_chat
    start_recording
    assert_text RECORDING
    close_chat
    click_button "Ask Cooking Cat"

    assert_selector "button[aria-label='Start recording']"
    assert_no_text RECORDING
  end

  test "the chat says recordings are not saved" do
    open_voice_chat

    assert_text NOTE
  end

  test "dictation fills the input without sending" do
    open_voice_chat
    with_fake_transcription("can I use oil?") do
      dictate

      assert_field "message_content", with: "can I use oil?"
    end
    assert_equal 0, Message.count
  end

  test "dictation appends to typed text" do
    open_voice_chat
    fill_in "message_content", with: "Also"
    with_fake_transcription("can I use oil?") do
      dictate

      assert_field "message_content", with: "Also can I use oil?"
    end
  end

  test "dictation leaves a read-only input alone" do
    open_voice_chat
    page.execute_script(<<~JS)
      document.querySelector("#message_content").readOnly = true
      document.querySelector(".chat-panel").dispatchEvent(
        new CustomEvent("voice-input:transcribed", { detail: { text: "hello" } }))
    JS

    assert_field "message_content", with: "", readonly: true
  end

  test "words dictated while a reply is on its way are added once it arrives" do
    open_voice_chat
    gate = Queue.new
    with_fake_llm(gate:) do
      send_message "first"
      assert_selector "[data-chat-pending]", count: 2
      with_fake_transcription("and then?") do
        dictate
        assert_selector "button[aria-label='Start recording']:not(:disabled)"
        assert_field "message_content", with: "", readonly: true
        gate.push(true)

        assert_selector "[data-message-role='assistant']"
        assert_field "message_content", with: "and then?", readonly: false
      end
    end
    assert_equal 2, Message.count
  end

  test "words dictated during a failed send are added to the kept text" do
    Capybara.raise_server_errors = false
    open_voice_chat
    gate = Queue.new
    with_failing_send(gate:) do
      send_message "first"
      assert_selector "[data-chat-pending]", count: 2
      with_fake_transcription("and then?") do
        dictate
        assert_selector "button[aria-label='Start recording']:not(:disabled)"
        gate.push(true)

        assert_text "Couldn't send your message."
        assert_field "message_content", with: "first and then?", readonly: false
      end
    end
    page.server.reset_error! # the simulated failure, or it is raised during cleanup
  ensure
    Capybara.raise_server_errors = true
  end

  test "a reply arriving while recording is not read into the mic" do
    open_speaking_chat
    find(TOGGLE).click
    gate = Queue.new
    with_fake_llm(gate:) do
      send_message "hi"
      dictate_silently
      gate.push(true)

      assert_selector "[data-message-role='assistant']"
      assert_equal "", spoken
    end
  end

  test "closing the chat releases the mic and drops the transcript" do
    open_voice_chat
    gate = Queue.new
    with_fake_transcription("too late", gate:) do
      dictate
      close_chat
      gate.push(true)
      click_button "Ask Cooking Cat"

      assert_selector "#cookChatModal.show button[aria-label='Start recording']:not(:disabled)"
      assert_equal 1, mic_count("stopped")
      sleep 0.5 # give a late transcript the chance to show up
      assert_field "message_content", with: ""
    end
  end

  test "closing the chat while recording releases the mic" do
    open_voice_chat
    start_recording
    assert_selector "button[aria-label='Stop recording']"
    close_chat

    assert_eventually { mic_count("stopped") == 1 }
  end

  test "a recording the device stops itself clears its time limit" do
    open_voice_chat
    page.execute_script(<<~JS)
      const [set, clear] = [window.setTimeout, window.clearTimeout]
      window.setTimeout = (fn, ms) => { const id = set(fn, ms); if (ms === 60000) window.limit = id; return id }
      window.clearTimeout = (id) => { if (id === window.limit) window.limitCleared = true; clear(id) }
    JS
    gate = Queue.new
    with_fake_transcription("hello", gate:) do
      start_recording
      assert_selector "button[aria-label='Stop recording']"
      page.execute_script("window.fakeMic.recorder.stop()")

      assert_selector "button[aria-label='Start recording']:disabled"
      assert page.evaluate_script("window.limitCleared === true")
      gate.push(true)
      assert_field "message_content", with: "hello"
    end
  end

  test "leaving the page while recording releases the mic" do
    open_voice_chat
    start_recording
    assert_selector "button[aria-label='Stop recording']"
    page.execute_script("Turbo.visit('#{recipes_path}')")
    assert_selector "h1", text: "Recent Recipes"

    assert_equal 1, mic_count("stopped")
  end

  test "leaving the page drops a pending transcript" do
    open_voice_chat
    gate = Queue.new
    with_fake_transcription("too late", gate:) do
      dictate
      page.execute_script("Turbo.visit('#{recipes_path}')")
      assert_selector "h1", text: "Recent Recipes"
      assert_equal 1, mic_count("stopped")
      gate.push(true)
      sleep 0.5 # give a late transcript the chance to show up
      go_back
      click_button "Ask Cooking Cat"

      assert_field "message_content", with: ""
    end
  end

  test "tapping twice while permission is pending starts one recorder" do
    open_voice_chat(pending: true)
    start_recording
    start_recording
    page.execute_script("window.fakeMic.grant()")

    assert_selector "button[aria-label='Stop recording']"
    assert_equal 1, mic_count("starts")
  end

  test "a denied mic shows a message and typing still works" do
    open_voice_chat(denied: true)
    start_recording

    assert_selector "[role='status']", text: "Couldn't use the microphone."
    with_fake_llm do
      send_message "help"
      assert_selector "[data-message-role='assistant']", text: "Use oil."
    end
  end

  test "a failed transcription shows a message" do
    open_voice_chat
    with_fake_transcription(nil, error: RubyLLM::Error.new("nope")) do
      dictate

      assert_selector "[role='status'].is-error", text: "Couldn't understand that. Please try again."
      assert_no_text TRANSCRIBING
      assert_field "message_content", with: ""
    end
  end

  test "mic still works after a message is sent" do
    open_voice_chat
    with_fake_llm do
      send_message "hi"
      assert_selector "[data-message-role='assistant']"
    end
    with_fake_transcription("and now?") do
      dictate

      assert_field "message_content", with: "and now?"
    end
  end

  test "a dictated substitution updates the cooking step" do
    open_voice_chat
    with_fake_transcription("I have no butter") do
      with_fake_llm(reply: "Use oil.", tool_args: substitution) do
        dictate
        assert_field "message_content", with: "I have no butter"
        find(".chat-send-button").click

        assert_selector "[data-message-role='assistant']", text: "Use oil."
        assert_selector "#instruction_content", text: "Heat the oil.", visible: :all
      end
    end
    assert_equal ["2 tbsp oil"], @cook_session.reload.adapted_ingredients[@recipe.id.to_s]
  end

  test "a dictated substitution updates the recipe page" do
    visit results_recipes_path(ingredients: [@egg.id], meal_type: "any")
    click_link "Pancakes"
    assert_button "Cook With Me"
    open_chat_with_mic
    with_fake_transcription("I have no butter") do
      with_fake_llm(reply: "Use oil.", tool_args: substitution) do
        dictate
        assert_field "message_content", with: "I have no butter"
        find(".chat-send-button").click

        assert_selector "[data-message-role='assistant']", text: "Use oil."
        assert_selector "#recipe_ingredients", text: "2 tbsp oil", visible: :all
        assert_selector "#recipe_instructions", text: "Heat the oil.", visible: :all
      end
    end
  end

  test "replies are silent by default" do
    open_speaking_chat
    assert_selector "#{TOGGLE}[aria-pressed='false']"
    ask_cat_aloud "hi", reply: "Use oil."

    assert_equal "", spoken
  end

  test "switching on reads new replies but not history" do
    Message.create!(cook_session: @cook_session, instruction: @instruction, role: "assistant", content: "Old news.")
    open_speaking_chat
    find(TOGGLE).click
    ask_cat_aloud "hi", reply: "**Use** oil.\n\n- Warm it first."

    assert_eventually { spoken.include?("Warm it first.") }
    assert_includes spoken, "Use oil."
    assert_not_includes spoken, "Old news"
    assert_not_includes spoken, "**"
  end

  test "a streamed reply is read once, after it is complete" do
    open_speaking_chat
    find(TOGGLE).click
    gate = Queue.new
    with_fake_llm do |llm|
      llm.define_singleton_method(:ask) do |*, &block|
        block.call(Struct.new(:content).new("Use "))
        gate.pop
        Struct.new(:content).new("Use warm oil.")
      end
      send_message "hi"
      assert_selector "[data-streaming='true']", text: "Use"
      assert_equal "", spoken

      gate.push(true)
      assert_selector "[data-streaming='false']", text: "Use warm oil."
      assert_eventually { spoken == "Use warm oil." }
    end
  ensure
    gate&.push(true)
  end

  test "the choice is remembered" do
    open_speaking_chat
    find(TOGGLE).click
    open_speaking_chat

    assert_selector "#{TOGGLE}[aria-pressed='true']"
  end

  test "switching off, closing the chat or recording stops speech" do
    open_speaking_chat
    find(TOGGLE).click

    assert_stops_speech { find(TOGGLE).click }
    find(TOGGLE).click
    assert_stops_speech { dictate_silently }
    assert_stops_speech { close_chat }
  end

  test "a reply arriving after the chat is closed is not read" do
    open_speaking_chat
    find(TOGGLE).click
    gate = Queue.new
    with_fake_llm(gate:) do
      send_message "hi"
      close_chat
      gate.push(true)

      assert_selector "[data-message-role='assistant']", visible: :all
      assert_equal "", spoken
    end
  end

  private

  TOGGLE = "button[aria-label='Read replies aloud']".freeze

  def open_speaking_chat
    open_voice_chat
    fake_speech
  end

  def ask_cat_aloud(text, reply:)
    with_fake_llm(reply:) do
      send_message text
      assert_selector "[data-message-role='assistant']", text: "oil"
    end
  end

  def dictate_silently
    start_recording
    assert_selector "button[aria-label='Stop recording']"
  end

  def assert_stops_speech
    before = speech_cancels
    yield
    assert_eventually { speech_cancels > before }
  end

  def substitution
    { situation: "No butter", revised_steps: [{ step_number: 1, content: "Heat the oil." }],
      revised_ingredients: ["2 tbsp oil"] }
  end

  def open_voice_chat(**mic)
    visit cook_session_instruction_path(@cook_session, @instruction)
    open_chat_with_mic(**mic)
  end

  def open_chat_with_mic(**mic)
    click_button "Ask Cooking Cat"
    assert_selector "#cookChatModal.show .chat-send-button"
    fake_microphone(**mic)
  end
end
