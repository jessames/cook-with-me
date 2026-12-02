module ApplicationHelper
  RECIPE_PLACEHOLDER_IMAGE = "recipe-placeholder.svg".freeze

  # Simple recipes without a photo yet (see SimpleRecipeImages) fall back to the placeholder.
  def recipe_image_source(recipe)
    recipe.image_url.presence || RECIPE_PLACEHOLDER_IMAGE
  end

  # Suggestions, a recipe opened from them and the cooking steps are all part of
  # the Home flow; Recent Recipes covers recipes opened any other way.
  def home_section?
    return true if controller_name == "pages" || controller_name == "instructions"

    controller_name == "recipes" && (action_name == "results" || (action_name == "show" && params[:ingredients].present?))
  end

  def recent_recipes_section?
    controller_name == "recipes" && !home_section?
  end

  # Converts GitHub-flavored markdown (e.g. Cooking Cat replies) to sanitized HTML.
  def render_markdown(text)
    return "".html_safe if text.blank?

    sanitize(Kramdown::Document.new(text, input: "GFM").to_html)
  end
end
