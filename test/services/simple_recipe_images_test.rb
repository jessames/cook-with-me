require "test_helper"
require "tmpdir"

class SimpleRecipeImagesTest < ActiveSupport::TestCase
  setup do
    @dir = Pathname(Dir.mktmpdir)
    FileUtils.touch(@dir.join("cwm-001.jpg"))
  end

  teardown { FileUtils.remove_entry(@dir) }

  test "image_url_for returns the asset path only when the file exists" do
    assert_equal "recipes/cwm-001.jpg", SimpleRecipeImages.image_url_for("cwm-001", dir: @dir)
    assert_nil SimpleRecipeImages.image_url_for("cwm-002", dir: @dir)
  end

  test "path_for points at the jpg in the images dir" do
    assert_equal @dir.join("cwm-001.jpg"), SimpleRecipeImages.path_for("cwm-001", dir: @dir)
  end

  test "sync! updates simple recipes and leaves TheMealDB recipes alone" do
    with_photo = Recipe.create!(name: "Zz One", external_id: "cwm-001")
    stale = Recipe.create!(name: "Zz Two", external_id: "cwm-002", image_url: "recipes/cwm-002.jpg")
    mealdb = Recipe.create!(name: "Zz Meal", external_id: "52772", image_url: "https://www.themealdb.com/x.jpg")

    assert_equal 2, SimpleRecipeImages.sync!(dir: @dir)
    assert_equal "recipes/cwm-001.jpg", with_photo.reload.image_url
    assert_nil stale.reload.image_url
    assert_equal "https://www.themealdb.com/x.jpg", mealdb.reload.image_url
    assert_equal 0, SimpleRecipeImages.sync!(dir: @dir)
  end

  test "sync! can be limited to some ids" do
    Recipe.create!(name: "Zz One", external_id: "cwm-001")
    other = Recipe.create!(name: "Zz Two", external_id: "cwm-002", image_url: "recipes/cwm-002.jpg")

    assert_equal 1, SimpleRecipeImages.sync!(["cwm-001"], dir: @dir)
    assert_equal "recipes/cwm-002.jpg", other.reload.image_url
  end
end
