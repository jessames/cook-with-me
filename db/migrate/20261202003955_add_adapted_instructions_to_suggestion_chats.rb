class AddAdaptedInstructionsToSuggestionChats < ActiveRecord::Migration[8.1]
  def change
    add_column :suggestion_chats, :adapted_instructions, :jsonb, default: {}, null: false
  end
end
