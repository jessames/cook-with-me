class AddAdaptationsToFavorites < ActiveRecord::Migration[8.1]
  def change
    add_column :favorites, :adapted_instructions, :jsonb, default: {}, null: false
    add_column :favorites, :adapted_ingredients, :jsonb, default: {}, null: false
  end
end
