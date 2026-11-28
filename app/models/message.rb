class Message < ApplicationRecord
  belongs_to :cook_session, optional: true
  belongs_to :suggestion_chat, optional: true
  belongs_to :instruction, optional: true

  validates :instruction, presence: true, if: :cook_session
  validate :part_of_a_conversation

  validates :role, inclusion: {
    in: %w[user assistant]
  }

  validates :content, presence: true

  def proposed_change?
    proposed_change.present?
  end

  def accepted?
    accepted_at.present?
  end

  private

  def part_of_a_conversation
    return if cook_session || suggestion_chat

    errors.add(:base, "must belong to a cooking session or a suggestion chat")
  end
end
