class CookSession < ApplicationRecord
  include AdaptedSteps

  has_many :messages, dependent: :destroy
  belongs_to :user
  belongs_to :recipe
  belongs_to :suggestion_chat, optional: true
  has_many :instruction

  # Everything said to Cooking Cat that this session should show and remember,
  # including what was said while choosing the recipe.
  def conversation
    suggestion_chat ? suggestion_chat.messages : messages
  end
end
