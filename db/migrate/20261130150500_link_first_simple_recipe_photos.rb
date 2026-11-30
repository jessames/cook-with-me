# Links photos committed after AttachSimpleRecipeImages already ran (which found none).
# Add another migration like this after each later batch of photos.
class LinkFirstSimpleRecipePhotos < ActiveRecord::Migration[8.1]
  def up
    if Recipe.none?
      say "Empty database — simple recipe images will be attached during seeding."
      return
    end

    say "Simple recipe images updated: #{SimpleRecipeImages.sync!}"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
