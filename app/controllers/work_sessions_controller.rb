# Lets the user end their cooking session from the cooking page. Unlike finishing a recipe, this doesn't mark it cooked.
class WorkSessionsController < ApplicationController
  def destroy
    ActiveRecord::Base.transaction do
      current_user.cook_sessions.destroy_all
      current_user.suggestion_chats.destroy_all
    end

    if params[:keep_picks].present?
      # Left through the Home link: the ingredient picker keeps what they had picked.
      redirect_to root_path, notice: "Session ended."
    else
      redirect_to root_path(fresh: 1), notice: "Session ended. Let's start over!"
    end
  end
end
