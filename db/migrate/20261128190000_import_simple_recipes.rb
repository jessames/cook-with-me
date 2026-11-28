class ImportSimpleRecipes < ActiveRecord::Migration[8.1]
  def up
    if Recipe.none? && Ingredient.none?
      say "Empty database — simple recipes will be imported during seeding."
      return
    end

    # Creates and classifies any new ingredients the simple recipes use.
    RecipeDataImportService.new.call
    SimpleRecipeImportService.new.call
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
