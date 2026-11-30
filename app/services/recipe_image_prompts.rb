# Builds copy-ready ChatGPT prompts (one per simple recipe) for making recipe photos by hand.
# Used by `bin/rails recipes:image_prompts`.
class RecipeImagePrompts
  STYLE = "For every dish I send, create one realistic, square food photograph of a home-cooked dish, " \
          "plated on a simple plate or bowl on a light wooden table, natural daylight, shallow depth of field, " \
          "shot from slightly above, the dish fills the frame. No text, no hands, no people, no logos. " \
          "Make it look like the named dish; the listed ingredients are its main visible ones.".freeze

  # Staples you can't see in a finished dish, left out so the photo doesn't show them as sides.
  HIDDEN_INGREDIENTS = [
    "salt", "black pepper", "pepper", "water", "cold water", "warm water", "oil", "olive oil",
    "extra virgin olive oil", "vegetable oil", "sunflower oil", "sugar", "flour", "plain flour",
    "all purpose flour", "baking powder", "butter", "unsalted butter"
  ].freeze

  INBOX = "tmp/recipe_images/inbox/".freeze

  def initialize(recipes)
    @recipes = recipes
  end

  def prompt_for(recipe)
    ingredients = recipe.fetch("measurements").map { _1.fetch("ingredient_name") } - HIDDEN_INGREDIENTS
    serving = recipe.fetch("instructions").last.to_s.strip.delete_suffix(".")
    "Square realistic food photo of \"#{recipe.fetch('name')}\": #{ingredients.join(', ')}. #{serving}. " \
      "Natural daylight, simple plate, light wooden table, no text."
  end

  def markdown(ids: nil)
    [header, *selected(ids).map { section(_1) }].join("\n")
  end

  private

  def selected(ids)
    return @recipes unless ids

    by_id = @recipes.index_by { _1.fetch("external_id") }
    ids.filter_map { by_id[_1] }
  end

  def header
    <<~MD
      # Recipe image prompts

      **How to use**

      1. Start a new ChatGPT chat and paste the style block below first.
      2. Paste one recipe prompt at a time and download the image.
      3. Start a new chat every 15–20 images and paste the style block again.
      4. Once you have a photo you like, attach it as a style reference ("match this style").
      5. Save each image as `cwm-XXX.png` (the heading of its section) into `#{INBOX}`.
      6. Run `bin/rails recipes:import_images`.

      **Style block**

      ```
      #{STYLE}
      ```
    MD
  end

  def section(recipe)
    <<~MD
      ## #{recipe.fetch('external_id')} — #{recipe.fetch('name')}

      ```
      #{prompt_for(recipe)}
      ```
    MD
  end
end
