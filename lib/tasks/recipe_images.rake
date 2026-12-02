namespace :recipes do
  # Five varied recipes for trying out the photo style before doing all 220.
  image_test_ids = %w[cwm-001 cwm-054 cwm-133 cwm-208 cwm-031]
  work_dir = Rails.root.join("tmp", "recipe_images")

  desc "Write ChatGPT prompts for simple recipe photos to tmp/recipe_images/prompts.md (IDS=test or IDS=cwm-001,...)"
  task image_prompts: :environment do
    recipes = SimpleRecipeImportService.new.recipes
    ids = case ENV.fetch("IDS", "")
          when "" then nil
          when "test" then image_test_ids
          else ENV.fetch("IDS").split(",").map(&:strip)
          end
    unknown = Array(ids) - recipes.map { _1["external_id"] }
    abort "Unknown recipe ids: #{unknown.join(', ')}" if unknown.any?

    FileUtils.mkdir_p(work_dir.join("inbox"))
    path = work_dir.join("prompts.md")
    File.write(path, RecipeImagePrompts.new(recipes).markdown(ids: ids))
    puts "Prompts for #{ids&.size || recipes.size} recipes written to #{path}"
  end
end

namespace :recipes do
  inbox = Rails.root.join("tmp", "recipe_images", "inbox")

  desc "Resize photos from tmp/recipe_images/inbox/ into app/assets/images/recipes/ and link them to recipes"
  task import_images: :environment do
    unless inbox.directory? && inbox.children.any?
      puts "No photos in #{inbox}. Save them there as cwm-XXX.png (see `bin/rails recipes:image_prompts`)."
      next
    end

    known_ids = SimpleRecipeImportService.new.recipes.map { _1["external_id"] }
    result = RecipeImageImporter.new(inbox: inbox, known_ids: known_ids).call
    linked = SimpleRecipeImages.sync!(result[:imported])

    puts "Imported #{result[:imported].size}: #{result[:imported].join(', ')}"
    puts "Linked #{linked} recipes in this database."
    result[:skipped].each { |file, reason| puts "  skipped #{file}: #{reason}" }
    puts "Still missing #{result[:missing].size} photos."
    puts "Next: commit app/assets/images/recipes/. After the final batch, add a migration calling " \
         "SimpleRecipeImages.sync! so other databases pick up the photos."
  end
end
