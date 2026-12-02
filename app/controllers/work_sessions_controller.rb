# Lets the user end their cooking session from the cooking page and start over. Unlike finishing a recipe, this doesn't mark it cooked.
class WorkSessionsController < ApplicationController
  def destroy
    ActiveRecord::Base.transaction do
      current_user.cook_sessions.destroy_all
      current_user.suggestion_chats.destroy_all
    end
    forget_resume_path

    redirect_to root_path(fresh: 1), notice: "Session ended. Let's start over!"
  end
end
