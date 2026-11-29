module ApplicationHelper
  RECIPE_PLACEHOLDER_IMAGE = "recipe-placeholder.svg".freeze

  # Recipes added from db/data/simple_recipes.json have no photo yet.
  def recipe_image_source(recipe)
    recipe.image_url.presence || RECIPE_PLACEHOLDER_IMAGE
  end

  # Converts GitHub-flavored markdown (e.g. Cooking Cat replies) to sanitized HTML.
  def render_markdown(text)
    return "".html_safe if text.blank?

    sanitize(Kramdown::Document.new(text, input: "GFM").to_html)
  end
end
