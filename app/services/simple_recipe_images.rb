# Photos for the hand-written simple recipes live in app/assets/images/recipes/<external_id>.jpg
# (made in ChatGPT, imported with `bin/rails recipes:import_images`). A recipe's image_url is the
# relative asset path when its file exists, otherwise nil so views fall back to the placeholder.
module SimpleRecipeImages
  DIR = Rails.root.join("app", "assets", "images", "recipes")

  module_function

  def path_for(external_id, dir: DIR)
    Pathname(dir).join("#{external_id}.jpg")
  end

  def image_url_for(external_id, dir: DIR)
    "recipes/#{external_id}.jpg" if path_for(external_id, dir: dir).file?
  end

  # Sets image_url on simple recipes (all, or only external_ids). Returns how many changed.
  def sync!(external_ids = nil, dir: DIR)
    scope = Recipe.where("external_id LIKE ?", "#{SimpleRecipeValidator::ID_PREFIX}%")
    scope = scope.where(external_id: external_ids) if external_ids
    scope.count do |recipe|
      url = image_url_for(recipe.external_id, dir: dir)
      next false if recipe.image_url == url

      recipe.update_columns(image_url: url) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
