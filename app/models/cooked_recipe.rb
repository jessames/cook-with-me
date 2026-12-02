# The latest version of a recipe a user finished cooking, with any edits
# Cooking Cat made for them. Listed under Recent Recipes.
class CookedRecipe < ApplicationRecord
  include AdaptedSteps

  belongs_to :user
  belongs_to :recipe

  validates :recipe_id, uniqueness: { scope: :user_id }
end
