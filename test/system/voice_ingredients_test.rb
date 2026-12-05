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

  test "quantities, units and filler words are not reported" do
    say "Two eggs, 200 grams of spinach, 1.5kg tomatoes and some cheese in the fridge." do
      assert_selected "eggs", "spinach", "tomatoes", "cheese"
      assert_no_text "Not found"
    end
  end

  test "an unknown word said twice is listed once" do
    say "dragonfruit, dragonfruit" do
      assert_selector "[role='status']", exact_text: "Not found: dragonfruit"
    end
  end

  test "the not found line clears when the cook searches" do
    say "dragonfruit" do
      assert_text "Not found: dragonfruit"
    end
    fill_in "ingredient-search", with: "spin"

    assert_no_text "Not found"
  end

  test "a clip with no ingredients and nothing unknown says so" do
    say "Um, I have some." do
      assert_text "Nothing recognised. Please try again."
    end
  end

  test "leaving the page while recording releases the mic" do
    start_recording
    assert_selector "button[aria-label='Stop recording']"
    page.execute_script("Turbo.visit('#{recipes_path}')")
    assert_selector "h1", text: "Recent Recipes"

    assert_equal 1, mic_count("stopped")
  end

  test "leaving the page drops a pending transcript" do
    gate = Queue.new
    with_fake_transcription("eggs", gate:) do
      dictate
      page.execute_script("Turbo.visit('#{recipes_path}')")
      assert_selector "h1", text: "Recent Recipes"
      assert_equal 1, mic_count("stopped")
      gate.push(true)
      sleep 0.5 # give a late transcript the chance to show up
      page.execute_script("Turbo.visit('#{root_path}')")

      assert_selector "h1", text: "What's in your kitchen?"
      assert_no_selector CARD
    end
  end

  test "the picker shows that it is recording and that recordings are not saved" do
    assert_text "Cook With Me doesn't save recordings."
    start_recording

    assert_selector "button[aria-label='Stop recording'] i.fa-stop"
    assert_text "Recording… tap the stop button when you're done."
  end

  test "browsers that cannot record show neither the mic nor the note" do
    page.execute_script("window.MediaRecorder = undefined; Turbo.visit('#{recipes_path}')")
    assert_selector "h1", text: "Recent Recipes"
    page.execute_script("Turbo.visit('#{root_path}')")

    assert_selector "h1", text: "What's in your kitchen?"
    assert_no_selector "button[aria-label='Start recording']"
    assert_no_text "doesn't save recordings"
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
