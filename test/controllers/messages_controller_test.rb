require "test_helper"

class MessagesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  # Stands in for the network-backed chat; runs the real tool when given arguments.
  class FakeChat
    attr_reader :system_prompt

    def initialize(tool_arguments: nil, error: nil)
      @tool_arguments = tool_arguments
      @error = error
    end

    def add_message(**) = self

    def with_tools(tool)
      @tool = tool
      self
    end

    def with_instructions(text)
      @system_prompt = text
      self
    end

    def ask(_content)
      raise @error if @error

      @tool.call(**@tool_arguments) if @tool_arguments
      RubyLLM::Message.new(role: :assistant, content: "Meow advice")
    end
  end

  setup do
    recipe = Recipe.create!(name: "Soup")
    recipe.measurements.create!(ingredient: Ingredient.create!(name: "leek"), measure_value: "2", measure_unit: "cups")
    @first, @second = ["Chop it", "Pour cream"].each_with_index.map do |text, i|
      recipe.instructions.create!(instruction_number: i + 1, instruction_content: text)
    end
    user = User.create!(email: "cook@example.com", password: "password")
    @cook_session = CookSession.create!(recipe:, user:)
    sign_in user
  end

  def send_message(chat)
    original = RubyLLM.method(:chat)
    RubyLLM.define_singleton_method(:chat) { |*, **| chat }
    post cook_session_messages_path(@cook_session),
         params: { message: { content: "No cream", instruction_id: @second.id } }, as: :turbo_stream
  ensure
    RubyLLM.define_singleton_method(:chat, original)
  end

  def adapting_chat
    FakeChat.new(tool_arguments: { situation: "No cream",
                                   revised_steps: [{ "step_number" => 2, "content" => "Pour <milk>" }],
                                   revised_ingredients: [] })
  end

  test "appends both messages and keeps the form on the current step" do
    send_message FakeChat.new
    assert_response :success
    assert_select "turbo-stream[action=append][target=messages]" do
      assert_select "template", text: /No cream.*Meow advice/m
    end
    assert_includes response.body, %(value="#{@second.id}")
  end

  test "does not refresh the step when the tool did not update it" do
    send_message FakeChat.new
    assert_response :success
    assert_select "turbo-stream[target=instruction_content]", count: 0
  end

  test "refreshes the step, escaped, when the tool updated it" do
    send_message adapting_chat
    assert_response :success
    assert_select "turbo-stream[action=update][target=instruction_content]", count: 1
    assert_includes response.body, "Pour &lt;milk&gt;"
  end

  test "step page shows the adapted text" do
    @cook_session.update!(adapted_instructions: { @second.id.to_s => "Pour milk" })
    get cook_session_instruction_path(@cook_session, @second)
    assert_select "#instruction_content", text: "Pour milk"
  end

  test "system prompt has ingredients, adapted steps and the current step" do
    @cook_session.update!(adapted_instructions: { @second.id.to_s => "Pour milk" })
    chat = FakeChat.new
    send_message chat
    prompt = chat.system_prompt
    assert_includes prompt, "2 cups leek"
    assert_includes prompt, "Step 1: Chop it"
    assert_includes prompt, "Step 2: Pour milk"
    assert_includes prompt, "current step is step 2"
    assert_includes prompt, "instruction_update"
  end

  test "an LLM failure becomes a friendly reply" do
    send_message FakeChat.new(error: RubyLLM::Error.new("boom"))
    assert_response :success
    assert_match(/try again/i, Message.where(role: "assistant").last.content)
  end
end
