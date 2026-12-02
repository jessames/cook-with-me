class CreateCookedRecipes < ActiveRecord::Migration[8.1]
  def change
    create_table :cooked_recipes do |t|
      t.references :user, null: false, foreign_key: true
      t.references :recipe, null: false, foreign_key: true
      t.jsonb :adapted_instructions, default: {}, null: false
      t.jsonb :adapted_ingredients, default: {}, null: false

      t.timestamps
    end
    add_index :cooked_recipes, %i[user_id recipe_id], unique: true
  end
end
