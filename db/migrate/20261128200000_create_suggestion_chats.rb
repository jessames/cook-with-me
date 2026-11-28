class CreateSuggestionChats < ActiveRecord::Migration[8.1]
  def change
    create_table :suggestion_chats do |t|
      t.references :user, null: false, foreign_key: true
      t.string :ingredient_key, null: false
      t.string :meal_type, null: false
      t.timestamps
    end
    add_index :suggestion_chats, %i[user_id ingredient_key meal_type], unique: true,
                                                                       name: "index_suggestion_chats_on_search"

    add_reference :cook_sessions, :suggestion_chat, foreign_key: { on_delete: :nullify }
    add_reference :messages, :suggestion_chat, foreign_key: true

    # Messages sent while choosing a recipe have no cooking session or step yet.
    change_column_null :messages, :cook_session_id, true
    change_column_null :messages, :instruction_id, true
  end
end
