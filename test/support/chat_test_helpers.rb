# Shared by the browser tests that use the Cooking Cat chat.
module ChatTestHelpers
  # Stands in for RubyLLM.chat so no OpenAI calls are made, and records what it
  # was given. Pass a Queue as +gate+ to hold the reply until something is pushed.
  # Pass +tool_args+ to have it call its first tool with them before replying.
  class FakeChat
    attr_reader :system_prompt, :history, :tools

    def initialize(reply:, error:, gate:, tool_args: nil)
      @reply = reply
      @tool_args = tool_args
      @error = error
      @gate = gate
      @history = []
      @tools = []
    end

    def add_message(role:, content:)
      @history << [role.to_s, content]
    end

    def with_tools(*tools)
      @tools.concat(tools)
      self
    end

    def with_instructions(text)
      @system_prompt = text
      self
    end

    def ask(*)
      @gate&.pop
      raise @error if @error

      @tools.first.call(**@tool_args) if @tool_args && @tools.any?

      Struct.new(:content).new(@reply)
    end
  end

  def with_fake_llm(reply: "Use oil.", error: nil, gate: nil, tool_args: nil)
    original = RubyLLM.method(:chat)
    fake = FakeChat.new(reply:, error:, gate:, tool_args:)
    RubyLLM.define_singleton_method(:chat) { |*, **| fake }
    yield fake
  ensure
    gate&.push(true) # never leave the server thread blocked
    RubyLLM.define_singleton_method(:chat, original)
  end

  # Makes sending a message fail on the server (model errors are answered with an apology
  # instead). Pass a Queue as +gate+ to hold the request until something is pushed.
  def with_failing_send(gate: nil)
    original = AssistantReplyJob.method(:perform_later)
    AssistantReplyJob.define_singleton_method(:perform_later) do |*, **|
      gate&.pop
      raise "send failed"
    end
    yield
  ensure
    gate&.push(true)
    AssistantReplyJob.define_singleton_method(:perform_later, original)
  end

  def send_message(text)
    fill_in placeholder: "Ask Cooking Cat anything...", with: text
    find(".chat-send-button").click
  end

  # Bootstrap ignores a close click while the modal is still fading in, so retry
  def close_chat
    assert_eventually do
      find("#cookChatModal .chat-back-button").click if page.has_css?("#cookChatModal.show", wait: 0)
      page.has_no_css?("#cookChatModal.show", wait: 0.5)
    end
  end

  def assert_eventually
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + Capybara.default_max_wait_time
    until (result = yield)
      break if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.05
    end
    assert result, "condition was never met"
  end
end
