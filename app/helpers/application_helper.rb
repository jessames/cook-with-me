module ApplicationHelper
  RECIPE_PLACEHOLDER_IMAGE = "recipe-placeholder.svg".freeze

  # Simple recipes without a photo yet (see SimpleRecipeImages) fall back to the placeholder.
  def recipe_image_source(recipe)
    recipe.image_url.presence || RECIPE_PLACEHOLDER_IMAGE
  end

  CONFIRM_END_SESSION = {
    turbo_confirm: "Going back to the ingredients ends this cooking session. " \
                   "Your chat and any adapted steps will be cleared.",
    turbo_confirm_title: "End your cooking session?",
    turbo_confirm_button: "End session",
    turbo_confirm_cancel: "Keep cooking"
  }.freeze

  # The actual cooking steps, where leaving the picker flow ends a session.
  def cooking_step?
    controller_name == "instructions" && action_name == "show"
  end

  # Always leads back to the ingredient picker, which remembers what was picked.
  # From a cooking step the user is first asked whether to end the session.
  def home_link(**, &)
    return link_to(root_path, **, data: { turbo_prefetch: false }, &) unless cooking_step?

    button_to(work_session_path(keep_picks: 1), method: :delete, form_class: "home-link-form",
                                                form: { data: CONFIRM_END_SESSION }, **, &)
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
