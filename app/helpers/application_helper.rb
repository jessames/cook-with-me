module ApplicationHelper
  RECIPE_PLACEHOLDER_IMAGE = "recipe-placeholder.svg".freeze

  # Recipes added from db/data/simple_recipes.json have no photo yet.
  def recipe_image_source(recipe)
    recipe.image_url.presence || RECIPE_PLACEHOLDER_IMAGE
  end
end
