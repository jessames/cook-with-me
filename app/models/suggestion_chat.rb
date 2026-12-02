# The conversation with Cooking Cat for one recipe search. It starts on the
# suggestions page and carries into any cooking session begun from it.
class SuggestionChat < ApplicationRecord
  include AdaptedSteps

  belongs_to :user
  has_many :messages, dependent: :destroy
  has_many :cook_sessions, dependent: :nullify

  validates :ingredient_key, :meal_type, presence: true

  # Identifies a search, regardless of the order the ingredients were picked in.
  def self.search_attributes(ingredient_ids, meal_type)
    ids = Array(ingredient_ids).compact_blank.map(&:to_i).uniq.sort
    { ingredient_key: ids.join(","), meal_type: meal_type.presence || "any" }
  end

  def ingredient_ids
    ingredient_key.split(",").map(&:to_i)
  end

  def suggestions(set: 1)
    RecipeMatcher.new(ingredient_ids, meal_type: meal_type, set:).call
  end
end
