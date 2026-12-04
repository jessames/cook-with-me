class AddNoteToFavorites < ActiveRecord::Migration[8.1]
  def change
    add_column :favorites, :note, :text
  end
end
