module ApplicationHelper
  # Converts GitHub-flavored markdown (e.g. Cooking Cat replies) to sanitized HTML.
  def render_markdown(text)
    return "".html_safe if text.blank?

    sanitize(Kramdown::Document.new(text, input: "GFM").to_html)
  end
end
