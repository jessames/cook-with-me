require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  test "the login page has no forgot password link" do
    get new_user_session_path

    assert_response :success
    assert_select "a", text: /Forgot your password/, count: 0
    assert_select "a[href=?]", new_user_registration_path, text: "Sign up"
  end

  test "there is no password reset, since the app sends no emails" do
    assert_not User.devise_modules.include?(:recoverable)
    get "/users/password/new"
    assert_response :not_found
  end
end
