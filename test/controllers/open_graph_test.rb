require "test_helper"

class OpenGraphTest < ActionDispatch::IntegrationTest
  test "root has the Open Graph tags for a logged-out visitor" do
    get root_url

    assert_response :success
    %w[title description type url image].each do |name|
      assert_select "head meta[property='og:#{name}'][content]:not([content=''])", 1, "missing og:#{name}"
    end
    assert_select "meta[property='og:url'][content=?]", root_url
    assert_select "meta[property='og:image'][content^=?]", "http://www.example.com/assets/og-image"
  end

  test "og:url leaves out the query string" do
    get root_url(fresh: 1)

    assert_select "meta[property='og:url'][content=?]", root_url
  end

  test "the login page has them too" do
    get new_user_session_url

    assert_select "head meta[property='og:image']", 1
  end
end
