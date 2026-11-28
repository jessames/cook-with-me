require "test_helper"

class InstructionUpdateToolTest < ActiveSupport::TestCase
  setup do
    @recipe = Recipe.create!(name: "Soup")
    # Numbers are deliberately not contiguous
    @steps = [1, 2, 4].map do |n|
      @recipe.instructions.create!(instruction_number: n, instruction_content: "Original #{n}")
    end
    @user = User.create!(email: "cook@example.com", password: "password")
    @cook_session = CookSession.create!(recipe: @recipe, user: @user)
    @tool = InstructionUpdateTool.new(cook_session: @cook_session, current_instruction: @steps[1])
  end

  def call(*steps, situation: "No cream")
    @tool.call(situation:, revised_steps: steps.map { |n, text| { "step_number" => n, "content" => text } })
  end

  def texts(session = @cook_session) = @steps.map { session.reload.text_for(_1) }

  def assert_rejected(result)
    assert result[:error].present?
    assert_not @tool.updated?
    assert_equal ["Original 1", "Original 2", "Original 4"], texts
  end

  test "is exposed to the model as instruction_update" do
    assert_equal "instruction_update", @tool.name
  end

  test "schema asks for the situation and numbered steps" do
    schema = @tool.parameters_schema
    assert_equal %w[revised_steps situation], schema["properties"].keys.sort
    item = schema["properties"]["revised_steps"]["items"]
    assert_equal %w[content step_number], item["properties"].keys.sort
  end

  test "updates steps by number and leaves the others alone" do
    result = call([4, "Use milk\nand stir"])
    assert result[:success]
    assert_equal [{ step_number: 4, content: "Use milk\nand stir" }], result[:updated_steps]
    assert @tool.updated?
    assert_equal ["Original 1", "Original 2", "Use milk\nand stir"], texts
  end

  test "later updates keep earlier adaptations" do
    call([2, "New 2"])
    call([4, "New 4"])
    assert_equal ["Original 1", "New 2", "New 4"], texts
  end

  test "does not touch the recipe or other sessions" do
    other = CookSession.create!(recipe: @recipe, user: @user)
    call([2, "New 2"])
    assert_equal "Original 2", @steps[1].reload.instruction_content
    assert_equal ["Original 1", "Original 2", "Original 4"], texts(other)
  end

  test "rejects a blank situation" do
    assert_rejected call([2, "New 2"], situation: " ")
  end

  test "rejects an empty list" do
    assert_rejected call
  end

  test "rejects blank content without saving the valid steps" do
    assert_rejected call([2, "New 2"], [4, " "])
  end

  test "rejects unknown step numbers without saving the valid steps" do
    assert_rejected call([2, "New 2"], [3, "Ghost"])
  end

  test "rejects steps before the current one" do
    assert_rejected call([1, "New 1"])
  end

  test "rejects malformed steps" do
    assert_rejected @tool.call(situation: "No cream", revised_steps: ["Use milk"])
  end

  test "rejects the same step twice" do
    assert_rejected call([2, "A"], [2, "B"])
  end
end
