class Favorite < ApplicationRecord
  include AdaptedSteps

  belongs_to :user
  belongs_to :recipe

  normalizes :note, with: ->(note) { note.strip.presence }

  validates :recipe_id, uniqueness: { scope: :user_id }
  validates :note, length: { maximum: 500 }
end
