require "csv"
require "json"

# Validates the recipe entries of db/data/simple_recipes.json.
class SimpleRecipeValidator
  ID_PREFIX = "cwm-".freeze
  MAX_NON_STAPLE_INGREDIENTS = 6
  MAX_INSTRUCTIONS = 8
  MEAL_TYPES = %w[breakfast lunch dinner snack dessert].freeze
  MEAL_SIZED_TYPES = %w[breakfast lunch dinner].freeze
  DISH_ROLES = %w[main side snack dessert starter].freeze
  FILLING_ROLES = %w[protein starch].freeze
  DATA_PATH = Rails.root.join("db", "data")

  def initialize(recipes)
    @recipes = recipes
  end

  def errors
    file_errors + @recipes.flat_map { |data| recipe_errors(data) }
  end

  # Role and staple flag per known ingredient name. Classified ingredients listed
  # in recipe_repairs.json count as known, so the data can be checked before
  # RecipeDataImportService has created them.
  def ingredient_info
    @ingredient_info ||= begin
      info = Ingredient.pluck(:name, :role, :is_pantry_staple).to_h do |name, role, staple|
        [name, { role: role, staple: staple }]
      end
      CSV.foreach(DATA_PATH.join("ingredient_classification.csv"), headers: true) do |row|
        name = row["ingredient_name"]
        info[name] = { role: row["role"], staple: row["is_pantry_staple"] == "true" } if known?(info, name)
      end
      info
    end
  end

  private

  def known?(info, name)
    info.key?(name) || pending_ingredient_names.include?(name)
  end

  def pending_ingredient_names
    @pending_ingredient_names ||= JSON.parse(File.read(DATA_PATH.join("recipe_repairs.json")))
                                      .fetch("ingredients").to_set { _1["name"] }
  end

  def file_errors
    ids = @recipes.map { |data| data["external_id"] }
    names = @recipes.map { |data| data["name"].to_s.downcase }
    taken = Recipe.where.not(external_id: ids).pluck(:name).to_set(&:downcase)

    duplicates(ids).map { |id| "Duplicate external_id: #{id}" } +
      duplicates(names).map { |name| "Duplicate name in file: #{name}" } +
      names.select { taken.include?(_1) }.map { |name| "Name already used by another recipe: #{name}" }
  end

  def duplicates(values)
    values.tally.select { |_value, count| count > 1 }.keys
  end

  def recipe_errors(data)
    label = "#{data['external_id']} #{data['name']}"
    (field_errors(data) + ingredient_errors(data) + instruction_errors(data))
      .map { |message| "#{label}: #{message}" }
  end

  def field_errors(data)
    meal_types = Array(data["meal_types"])
    [
      ("external_id must start with #{ID_PREFIX}" unless data["external_id"].to_s.start_with?(ID_PREFIX)),
      ("name is blank" if data["name"].to_s.strip.empty?),
      ("unknown dish_role #{data['dish_role']}" unless DISH_ROLES.include?(data["dish_role"])),
      ("meal_types is empty" if meal_types.empty?),
      ("unknown meal_types #{meal_types - MEAL_TYPES}" if (meal_types - MEAL_TYPES).any?)
    ].compact
  end

  def ingredient_errors(data)
    names = Array(data["measurements"]).map { |measurement| measurement["ingredient_name"] }
    missing = names.reject { |name| ingredient_info.key?(name) }
    return ["unknown ingredients #{missing}"] if missing.any?

    ingredients = names.map { |name| ingredient_info.fetch(name) }
    duplicates(names).map { |name| "ingredient listed twice: #{name}" } + content_errors(data, ingredients)
  end

  def content_errors(data, ingredients)
    non_staple = ingredients.count { |ingredient| !ingredient[:staple] }
    too_many = non_staple > MAX_NON_STAPLE_INGREDIENTS
    [
      ("no ingredients" if ingredients.empty?),
      ("#{non_staple} non-staple ingredients (max #{MAX_NON_STAPLE_INGREDIENTS})" if too_many),
      ("meal-sized recipe has no protein or starch" if meal_sized?(data) && !filling?(ingredients))
    ].compact
  end

  def instruction_errors(data)
    steps = Array(data["instructions"])
    [
      ("needs 1-#{MAX_INSTRUCTIONS} instructions" unless steps.size.between?(1, MAX_INSTRUCTIONS)),
      ("blank instruction" if steps.any? { |step| step.to_s.strip.empty? })
    ].compact
  end

  def meal_sized?(data)
    data["dish_role"] == "main" && Array(data["meal_types"]).intersect?(MEAL_SIZED_TYPES)
  end

  def filling?(ingredients)
    ingredients.any? { |ingredient| FILLING_ROLES.include?(ingredient[:role]) }
  end
end
