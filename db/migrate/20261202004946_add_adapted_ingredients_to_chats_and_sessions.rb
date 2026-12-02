class AddAdaptedIngredientsToChatsAndSessions < ActiveRecord::Migration[8.1]
  def change
    add_column :cook_sessions, :adapted_ingredients, :jsonb, default: {}, null: false
    add_column :suggestion_chats, :adapted_ingredients, :jsonb, default: {}, null: false
  end
end
