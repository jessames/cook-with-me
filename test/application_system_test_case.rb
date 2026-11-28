require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include Warden::Test::Helpers

  # Newer Chrome rejects the "*" origin that Capybara 3.40 passes when clearing
  # storage between tests. Clear cookies instead and carry on.
  module TolerateChromeStorageReset
    def reset!
      super
    rescue Selenium::WebDriver::Error::InvalidArgumentError => e
      raise unless e.message.include?("* is not a valid URL")

      delete_all_cookies
    end
  end
  Capybara::Selenium::Driver::ChromeDriver.prepend(TolerateChromeStorageReset)

  driven_by :selenium, using: :headless_chrome, screen_size: [400, 800]

  teardown { Warden.test_reset! }
end
