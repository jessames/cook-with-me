require "json"

# Imports the hand-written everyday recipes in db/data/simple_recipes.json.
# Run after RecipeDataImportService so new ingredients exist and are classified.
# Idempotent: recipes are upserted by external_id.
class SimpleRecipeImportService
  DEFAULT_PATH = Rails.root.join("db", "data", "simple_recipes.json")

  class InvalidData < StandardError; end

  attr_reader :recipes

  def initialize(path = DEFAULT_PATH, images_dir: SimpleRecipeImages::DIR)
    @recipes = JSON.parse(File.read(path)).fetch("recipes")
    @images_dir = images_dir
  end

  def errors
    SimpleRecipeValidator.new(@recipes).errors
  end

  def call
    problems = errors
    raise InvalidData, "Simple recipe data is invalid:\n#{problems.join("\n")}" if problems.any?

    ingredients = Ingredient.all.index_by(&:name)
    ActiveRecord::Base.transaction { @recipes.each { |data| import(data, ingredients) } }
    puts "Simple recipes imported: #{@recipes.size}"
  end

  private

  def import(data, ingredients)
    recipe = Recipe.find_or_initialize_by(external_id: data.fetch("external_id"))
    recipe.cooked = false if recipe.new_record?
    recipe.update!(
      name: data.fetch("name"), image_url: SimpleRecipeImages.image_url_for(recipe.external_id, dir: @images_dir),
      source_category: data["source_category"], dish_role: data.fetch("dish_role"),
      meal_types: data.fetch("meal_types"), recommendation_eligible: true, review_needed: false
    )

    RecipeContentSync.sync_measurements(recipe, data.fetch("measurements"), ingredients_by_name: ingredients)
    RecipeContentSync.sync_instructions(recipe, numbered(data.fetch("instructions")))
  end

  def numbered(steps)
    steps.each_with_index.map do |text, index|
      { "instruction_number" => index + 1, "instruction_content" => text }
    end
  end
end
