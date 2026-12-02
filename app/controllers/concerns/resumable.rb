# Remembers the page a user was working on (suggestions, a recipe from them, or a
# cooking step) so the Home link in the navbar can take them back to it.
module Resumable
  extend ActiveSupport::Concern

  included do
    helper_method :home_destination
  end

  private

  def remember_resume_path
    session[:resume_path] = request.fullpath
  end

  def forget_resume_path
    session.delete(:resume_path)
  end

  def resume_path
    session[:resume_path]
  end

  # Home takes the user back to whatever they were last doing.
  def home_destination
    resume_path.presence || root_path
  end
end
