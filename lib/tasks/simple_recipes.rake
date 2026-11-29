namespace :recipes do
  desc "Check db/data/simple_recipes.json without importing (errors, likely duplicates, stats)"
  task check_simple: :environment do
    service = SimpleRecipeImportService.new
    recipes = service.recipes
    errors = service.errors

    puts errors.any? ? "ERRORS (#{errors.size}):" : "No errors."
    errors.each { |error| puts "  #{error}" }

    SimpleRecipeCheck.similar_names(recipes).each do |name, existing|
      puts "  similar name: #{name} ~ #{existing}"
    end
    SimpleRecipeCheck.same_ingredients(recipes).each do |name, existing|
      puts "  same ingredients: #{name} = #{existing}"
    end

    puts SimpleRecipeCheck.stats(recipes)
    abort if errors.any?
  end
end

module SimpleRecipeCheck
  STOPWORDS = %w[and with the a of in on easy simple quick].freeze

  module_function

  def tokens(name)
    name.downcase.scan(/[a-z]+/).map { |word| word.delete_suffix("s") } - STOPWORDS
  end

  # Pairs of [new name, existing name] whose word sets overlap heavily.
  def similar_names(recipes)
    existing = Recipe.where.not(external_id: recipes.map { _1["external_id"] }).pluck(:name)
    others = existing + recipes.map { _1["name"] }
    pairs = recipes.flat_map do |data|
      others.filter_map { |other| [data["name"], other] if other != data["name"] && similar?(data["name"], other) }
    end
    pairs.uniq(&:sort)
  end

  def similar?(name, other)
    mine = tokens(name)
    theirs = tokens(other)
    (mine & theirs).size.to_f / (mine | theirs).size >= 0.6
  end

  # New recipes whose non-staple ingredient set equals an existing recipe's.
  def same_ingredients(recipes)
    staples = Ingredient.where(is_pantry_staple: true).pluck(:name).to_set
    existing = Recipe.includes(:ingredients).where.not(external_id: recipes.map { _1["external_id"] })
                     .to_h { |recipe| [recipe.name, recipe.ingredients.to_set(&:name) - staples] }
    recipes.flat_map do |data|
      mine = data["measurements"].to_set { _1["ingredient_name"] } - staples
      existing.select { |_name, theirs| theirs == mine && mine.size > 1 }.keys.map { [data["name"], _1] }
    end
  end

  def stats(recipes)
    info = SimpleRecipeValidator.new(recipes).ingredient_info
    counts = recipes.map { |data| data["measurements"].count { !info.dig(_1["ingredient_name"], :staple) } }
    average = counts.empty? ? 0 : (counts.sum.to_f / counts.size).round(1)
    "Recipes: #{recipes.size} | avg non-staple ingredients: #{average} | max: #{counts.max.to_i} | " \
      "meal types: #{recipes.flat_map { _1['meal_types'] }.tally.sort.to_h}"
  end
end
