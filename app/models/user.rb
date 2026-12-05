class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  # Not :recoverable: the app sends no emails, so there is no password reset.
  devise :database_authenticatable, :registerable,
         :rememberable, :validatable
  has_many :favorites
  has_many :cooked_recipes, dependent: :destroy
  has_many :cook_sessions
  has_many :suggestion_chats, dependent: :destroy
  has_many :recipes, through: :cook_sessions
end
