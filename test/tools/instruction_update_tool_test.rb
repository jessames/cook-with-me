require "test_helper"

class InstructionUpdateToolTest < ActiveSupport::TestCase
  setup do
    @recipe = Recipe.create!(name: "Soup")
    @recipe.measurements.create!(ingredient: Ingredient.create!(name: "cream"), measure_value: "200ml")
    # Numbers are deliberately not contiguous
    @steps = [1, 2, 4].map do |n|
      @recipe.instructions.create!(instruction_number: n, instruction_content: "Original #{n}")
    end
    @user = User.create!(email: "cook@example.com", password: "password")
    @cook_session = CookSession.create!(recipe: @recipe, user: @user)
    @tool = InstructionUpdateTool.new(recipe: @recipe, adaptations: @cook_session)
  end

  def call(*steps, situation: "No cream", ingredients: [])
    @tool.call(situation:, revised_steps: steps.map { |n, text| { "step_number" => n, "content" => text } },
               revised_ingredients: ingredients)
  end

  def texts(session = @cook_session) = @steps.map { session.reload.text_for(_1) }

  def assert_rejected(result)
    assert result[:error].present?
    assert_not @tool.updated?
    assert_equal ["Original 1", "Original 2", "Original 4"], texts
    assert_equal ["200ml cream"], @cook_session.reload.ingredient_lines_for(@recipe)
  end

  test "is exposed to the model as instruction_update" do
    assert_equal "instruction_update", @tool.name
  end

  test "schema asks for the situation and numbered steps" do
    schema = @tool.parameters_schema
    assert_equal %w[revised_ingredients revised_steps situation], schema["properties"].keys.sort
    assert_equal "string", schema["properties"]["revised_ingredients"]["items"]["type"]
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

  test "can adapt any step, including ones before the current step" do
    assert call([1, "New 1"])[:success]
    assert_equal ["New 1", "Original 2", "Original 4"], texts
  end

  test "rejects malformed steps" do
    assert_rejected @tool.call(situation: "No cream", revised_steps: ["Use milk"], revised_ingredients: [])
  end

  test "rejects the same step twice" do
    assert_rejected call([2, "A"], [2, "B"])
  end

  test "before cooking, every step of the previewed recipe can change and is saved on the chat" do
    chat = @user.suggestion_chats.create!(ingredient_key: "1", meal_type: "any")
    tool = InstructionUpdateTool.new(recipe: @recipe, adaptations: chat)
    result = tool.call(situation: "Vegetarian", revised_steps: [{ "step_number" => 1, "content" => "Use tofu" }],
                       revised_ingredients: [])

    assert result[:success]
    assert tool.updated?
    assert_equal ["Use tofu", "Original 2", "Original 4"], texts(chat)
    assert_equal ["Original 1", "Original 2", "Original 4"], texts
  end

  test "the chat hands over only the given recipe's adapted steps" do
    other = Recipe.create!(name: "Stew")
    other_step = other.instructions.create!(instruction_number: 1, instruction_content: "Stew it")
    chat = @user.suggestion_chats.create!(ingredient_key: "1", meal_type: "any")
    chat.adapt!(recipe: @recipe, steps: { @steps[0].id.to_s => "Use tofu", other_step.id.to_s => "Stew less" },
                ingredients: ["200g tofu"])
    chat.adapt!(recipe: other, ingredients: ["1 potato"])

    assert_equal({ adapted_instructions: { @steps[0].id.to_s => "Use tofu" },
                   adapted_ingredients: { @recipe.id.to_s => ["200g tofu"] } },
                 chat.adaptations_for(@recipe))
  end

  test "replaces the ingredient list along with the steps" do
    result = call([2, "Add the milk"], ingredients: ["200ml milk", " 1 pinch nutmeg "])
    assert result[:success]
    assert_equal ["200ml milk", "1 pinch nutmeg"], result[:updated_ingredients]
    assert_equal ["200ml milk", "1 pinch nutmeg"], @cook_session.reload.ingredient_lines_for(@recipe)
    assert_equal ["Original 1", "Add the milk", "Original 4"], texts
  end

  test "can change only the ingredients" do
    assert call(ingredients: ["150ml cream"])[:success]
    assert_equal ["150ml cream"], @cook_session.reload.ingredient_lines_for(@recipe)
    assert_equal ["Original 1", "Original 2", "Original 4"], texts
  end

  test "leaves the ingredients alone when no list is given" do
    call([2, "New 2"])
    assert_equal ["200ml cream"], @cook_session.reload.ingredient_lines_for(@recipe)
  end

  test "rejects blank ingredient lines without saving the steps" do
    assert_rejected call([2, "New 2"], ingredients: ["200ml milk", " "])
  end
end
