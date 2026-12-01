# Links the simple recipe photos in app/assets/images/recipes/ (AttachSimpleRecipeImages ran before
# any were committed). Add another migration like this if more photos are committed later.
class LinkSimpleRecipePhotos < ActiveRecord::Migration[8.1]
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
