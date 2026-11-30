require "test_helper"

class RecipeImagePromptsTest < ActiveSupport::TestCase
  def entry(id = "cwm-001", name = "Zz Eggs on Toast")
    {
      "external_id" => id, "name" => name,
      "measurements" => [
        { "ingredient_name" => "eggs", "measure_value" => "2" },
        { "ingredient_name" => "bread", "measure_value" => "2 slices" },
        { "ingredient_name" => "salt", "measure_value" => "pinch" }
      ],
      "instructions" => ["Toast the bread.", "Fry the eggs.", "Serve the eggs on the toast."]
    }
  end

  test "prompt names the dish, its visible ingredients and how it is served" do
    prompt = RecipeImagePrompts.new([entry]).prompt_for(entry)

    assert_includes prompt, "Zz Eggs on Toast"
    assert_includes prompt, "eggs"
    assert_includes prompt, "bread"
    assert_includes prompt, "Serve the eggs on the toast."
    assert_not_includes prompt, "salt"
  end

  test "markdown limits and orders recipes by ids" do
    md = RecipeImagePrompts.new([entry, entry("cwm-002", "Zz Beans"), entry("cwm-003", "Zz Soup")])
                           .markdown(ids: %w[cwm-002 cwm-001])

    assert_operator md.index("## cwm-002"), :<, md.index("## cwm-001")
    assert_not_includes md, "## cwm-003"
  end

  test "markdown includes the style block and where to save images" do
    md = RecipeImagePrompts.new([entry]).markdown

    assert_includes md, RecipeImagePrompts::STYLE
    assert_includes md, "tmp/recipe_images/inbox/"
  end

  test "markdown covers every real simple recipe" do
    md = RecipeImagePrompts.new(SimpleRecipeImportService.new.recipes).markdown

    assert_equal 220, md.scan(/^## cwm-/).size
  end
end
