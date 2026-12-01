require "test_helper"
require "tmpdir"
require "tempfile"

class SimpleRecipeImportServiceTest < ActiveSupport::TestCase
  setup do
    @eggs = Ingredient.create!(name: "zz eggs", role: "protein")
    @toast = Ingredient.create!(name: "zz bread", role: "starch")
    @chives = Ingredient.create!(name: "zz chives", role: "aromatic")
    @salt = Ingredient.create!(name: "zz salt", role: "seasoning", is_pantry_staple: true)
  end

  def entry(**overrides)
    {
      "external_id" => "cwm-001", "name" => "Zz Eggs on Toast", "source_category" => "Breakfast",
      "dish_role" => "main", "meal_types" => %w[breakfast],
      "measurements" => [
        { "ingredient_name" => "zz eggs", "measure_value" => "2" },
        { "ingredient_name" => "zz bread", "measure_value" => "2 slices" },
        { "ingredient_name" => "zz salt", "measure_value" => "pinch" }
      ],
      "instructions" => ["Toast the bread.", "Fry the eggs.", "Serve the eggs on the toast."]
    }.merge(overrides.transform_keys(&:to_s))
  end

  def service(*recipes, images_dir: Dir.mktmpdir)
    file = Tempfile.new(["simple_recipes", ".json"])
    file.write({ "version" => 1, "recipes" => recipes }.to_json)
    file.close
    SimpleRecipeImportService.new(file.path, images_dir: images_dir)
  end

  test "stores the photo path when the recipe has an image file" do
    Dir.mktmpdir do |dir|
      FileUtils.touch(File.join(dir, "cwm-001.jpg"))
      quietly { service(entry, images_dir: dir).call }
    end

    assert_equal "recipes/cwm-001.jpg", Recipe.find_by!(external_id: "cwm-001").image_url
  end

  def quietly(&) = capture_io(&)

  test "imports an eligible recipe with measurements and numbered steps" do
    quietly { service(entry).call }

    recipe = Recipe.find_by!(external_id: "cwm-001")
    assert recipe.recommendation_eligible
    refute recipe.review_needed
    assert_nil recipe.image_url
    assert_equal %w[breakfast], recipe.meal_types
    assert_equal ["zz bread", "zz eggs", "zz salt"], recipe.ingredients.map(&:name).sort
    assert_equal [1, 2, 3], recipe.instructions.order(:instruction_number).pluck(:instruction_number)
    assert_equal "Fry the eggs.", recipe.instructions.find_by(instruction_number: 2).instruction_content
  end

  test "rerunning is idempotent and applies edits" do
    quietly { service(entry).call }
    quietly { service(entry).call }
    assert_equal 1, Recipe.where(external_id: "cwm-001").count

    edited = entry(instructions: ["Fry the eggs and serve on toast."],
                   measurements: [{ "ingredient_name" => "zz eggs", "measure_value" => "3" }])
    quietly { service(edited).call }

    recipe = Recipe.find_by!(external_id: "cwm-001")
    assert_equal ["zz eggs"], recipe.ingredients.map(&:name)
    assert_equal 1, recipe.instructions.count
  end

  test "reports invalid entries and imports nothing" do
    too_many = (1..7).map { |n| Ingredient.create!(name: "zz extra #{n}", role: "produce") }
    bad = service(
      entry(external_id: "52772"),
      entry(external_id: "cwm-002", name: "Unknown", measurements: [{ "ingredient_name" => "zz nope" }]),
      entry(external_id: "cwm-003", name: "Too many",
            measurements: too_many.map { { "ingredient_name" => _1.name } }),
      entry(external_id: "cwm-004", name: "Not filling", measurements: [{ "ingredient_name" => "zz chives" }]),
      entry(external_id: "cwm-004", name: "Dup id", meal_types: %w[brunch], instructions: [])
    )

    errors = bad.errors.join("\n")
    assert_includes errors, "must start with cwm-"
    assert_includes errors, "unknown ingredients"
    assert_includes errors, "7 non-staple ingredients"
    assert_includes errors, "no protein or starch"
    assert_includes errors, "Duplicate external_id: cwm-004"
    assert_includes errors, "unknown meal_types"
    assert_includes errors, "needs 1-8 instructions"

    assert_raises(SimpleRecipeImportService::InvalidData) { bad.call }
    assert_equal 0, Recipe.where("external_id LIKE 'cwm-%'").count
  end

  test "rejects a name already used by another recipe" do
    Recipe.create!(name: "Zz Eggs on Toast", external_id: "99999")
    assert_includes service(entry).errors.join, "Name already used"
  end
end
