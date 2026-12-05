# Ingredient photos that TheMealDB files under a hyphenated name. db/seeds.rb builds links with
# `titleize`, which drops the hyphens, so these would otherwise 404.
module IngredientImageFixes
  BASE_URL = "https://www.themealdb.com/images/ingredients/".freeze

  # Our ingredient name => TheMealDB's file name (each confirmed to load)
  FILE_NAMES = {
    "all-purpose seasoning" => "All-purpose Seasoning",
    "birds-eye chillies" => "Birds-eye Chillies",
    "free-range egg, beaten" => "Free-range Egg, Beaten",
    "free-range eggs, beaten" => "Free-range Eggs, Beaten",
    "parmigiano-reggiano" => "Parmigiano-reggiano",
    "semi-skimmed milk" => "Semi-skimmed Milk",
    "stir-fry vegetables" => "Stir-fry Vegetables",
    "sun-dried tomatoes" => "Sun-Dried Tomatoes"
  }.freeze

  module_function

  # Returns how many ingredients changed.
  def sync!
    Ingredient.where(name: FILE_NAMES.keys).to_a.count do |ingredient|
      url = "#{BASE_URL}#{ERB::Util.url_encode(FILE_NAMES.fetch(ingredient.name))}.png"
      next false if ingredient.image_url == url

      ingredient.update_columns(image_url: url)
    end
  end
end
