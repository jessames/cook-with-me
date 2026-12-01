module ApplicationHelper
  RECIPE_PLACEHOLDER_IMAGE = "recipe-placeholder.svg".freeze

  # Simple recipes without a photo yet (see SimpleRecipeImages) fall back to the placeholder.
  def recipe_image_source(recipe)
    recipe.image_url.presence || RECIPE_PLACEHOLDER_IMAGE
  end

  # Converts GitHub-flavored markdown (e.g. Cooking Cat replies) to sanitized HTML.
  def render_markdown(text)
    return "".html_safe if text.blank?

    sanitize(Kramdown::Document.new(text, input: "GFM").to_html)
  end
end
