require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include Warden::Test::Helpers
  include ActiveJob::TestHelper

  # Cooking Cat replies are written by a background job, so browser tests have to really run jobs.
  def queue_adapter_for_test = ActiveJob::QueueAdapters::AsyncAdapter.new

  # Browser tests time out when run side by side, so keep Rails from parallelizing them.
  ActiveSupport::TestCase.parallelize(workers: :number_of_processors, threshold: 1_000)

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
