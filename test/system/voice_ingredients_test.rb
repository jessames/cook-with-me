require "application_system_test_case"
require "support/voice_test_helpers"

class VoiceIngredientsTest < ApplicationSystemTestCase
  include VoiceTestHelpers

  CARD = ".selected-ingredient-name".freeze

  setup do
    login_as User.create!(email: "cook@example.com", password: "password123")
    ["eggs", "tomatoes", "spinach", "cheese", "cream cheese"].each { |name| Ingredient.create!(name:) }
    visit root_path
    fake_microphone
  end

  test "spoken ingredients are added" do
    say "I've got an egg, tomato and spinach." do
      assert_selected "eggs", "tomatoes", "spinach"
      assert_no_text "Not found"
    end
  end

  test "the longest name wins" do
    say "Cream cheese" do
      assert_selected "cream cheese"
    end
  end

  test "unknown words are listed" do
    say "spinach and dragonfruit" do
      assert_selected "spinach"
      assert_text "Not found: dragonfruit"
    end
  end

  test "repeats are added once" do
    fill_in "ingredient-search", with: "spin"
    click_button "spinach"
    say "spinach, spinach and eggs" do
      assert_selected "spinach", "eggs"
    end
  end

  test "spoken picks are remembered and submitted" do
    say "eggs and spinach" do
      assert_selected "eggs", "spinach"
    end
    visit root_path

    assert_selected "eggs", "spinach"
    assert_selector "input[name='ingredients[]']", count: 2, visible: :all
  end

  private

  def say(text)
    with_fake_transcription(text) do
      dictate
      yield
    end
  end

  def assert_selected(*names)
    assert_selector CARD, count: names.size
    assert_equal names.sort, all(CARD).map { |card| card.text.downcase }.sort
  end
end
