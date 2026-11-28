class AddAdaptedInstructionsToCookSessions < ActiveRecord::Migration[8.1]
  def change
    add_column :cook_sessions, :adapted_instructions, :jsonb, default: {}, null: false
  end
end
