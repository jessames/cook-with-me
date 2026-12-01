# Photos for the 220 simple recipes

## Context
All 220 hand-written recipes (`db/data/simple_recipes.json`, `cwm-001`…`cwm-220`) show the same `recipe-placeholder.svg`, because `SimpleRecipeImportService` sets `image_url: nil` and `ApplicationHelper#recipe_image_source` falls back to the placeholder. Diana's problems with this: next to TheMealDB photos they look unfinished, they all look the same as each other, and users can't see what the meal will look like. Goal: one realistic photo per recipe, showing that actual dish, in TheMealDB's style (square, plated, natural light).

Decisions made:
- **How:** Diana generates the images by hand in ChatGPT (free with her plan), using prompts I generate from the recipe data. Test 5 first.
- **Where:** images are committed as 700×700 JPGs (~80 KB each) in `app/assets/images/recipes/<external_id>.jpg`. Served as fingerprinted, cached static assets, so the site doesn't get slower (3 images per results page, the same size as TheMealDB photos).

Approaches considered and rejected: the OpenAI API script (~$10–20, but Diana prefers $0); setting `image_url` by hand in the DB (ChatGPT gives no permanent URL, and manual edits are lost on reseed and never reach teammates or the deployed site); Active Storage/cloud (needs storage setup).

## Step 1: Prompt file (`recipes:image_prompts`)
Add `lib/tasks/recipe_images.rake`. The task reads `simple_recipes.json` (no DB needed) and writes `tmp/recipe_images/prompts.md`:
- At the top: a **style block** to paste once at the start of each ChatGPT chat, e.g. *"For every dish I send, create one realistic, square food photograph of a home-cooked dish, plated on a simple plate or bowl on a light wooden table, natural daylight, shallow depth of field, shot from slightly above, dish fills the frame. No text, no hands, no people, no logos. Show exactly the ingredients listed."*
- Then one section per recipe, headed with the filename to save as (`cwm-001`), followed by a one-paragraph prompt: dish name + visible ingredients (skip invisible staples like salt, oil and water) + how it's served or cooked, taken from the instructions (e.g. "scrambled eggs piled on buttered toast"). Each prompt also restates the style briefly, so it still works if pasted into a fresh chat.
- An optional `IDS=` arg limits the output to a subset; the default is all 220. For the test, it lists 5 varied recipes (a breakfast, a soup/salad, a pasta/rice main, a dessert, a snack).
- Tips for Diana at the top of the file: start a new chat every ~15–20 images and re-paste the style block; once she has a photo she likes, attach it as a style reference; save each download as `cwm-XXX.png` into `tmp/recipe_images/inbox/`.

## Step 2: Import (`recipes:import_images`)
Same rake file. For every `cwm-*.{png,jpg,jpeg,webp}` in `tmp/recipe_images/inbox/`:
- Check that the id exists in `simple_recipes.json` (warn and skip unknown ones).
- Centre-crop and resize to 700×700 JPG at quality ~82 with `ImageProcessing::MiniMagick` (the gem is already in the Gemfile; `magick` is installed), then write it to `app/assets/images/recipes/<id>.jpg`. Existing files are overwritten (that's how Diana redoes an image).
- Print a summary: imported, skipped, and the recipes still missing an image.

**Test checkpoint:** Diana makes the 5 test images, I run the import, and we look at them in the app next to TheMealDB recipes. If the style needs tweaking, I edit the style block and she regenerates. Then she does the remaining 215 at her own pace, importing as she goes.

## Step 3: Wiring (done during the test so the 5 show up in the app)
1. **Seed path:** in `SimpleRecipeImportService` (`app/services/simple_recipe_import_service.rb:36`), set `image_url` to `"recipes/#{external_id}.jpg"` when that file exists under `app/assets/images/recipes/`, otherwise `nil`. `image_tag` resolves relative asset names, so `recipe_image_source` and the three views (`recipes/results`, `recipes/show`, `favorites/index`) need no change. Update the helper comment. Add `loading: "lazy"` to those image tags.
2. **Existing DBs:** add an irreversible data migration `AttachSimpleRecipeImages` that sets `image_url` the same way for `cwm-` recipes and does nothing on an empty DB (same pattern as `ImportSimpleRecipes`). Images added in later batches need another run: the import task also updates `image_url` in the current DB for the ids it imported, and the final batch gets one more migration so teammates' DBs and the deployed site pick up everything.
3. CLAUDE.md: simple recipes now have images, plus the prompt and import workflow. The placeholder stays as the fallback.
4. Commit the design note to `docs/superpowers/specs/2026-11-30-simple-recipe-images-design.md`.

## Verification
- `bin/rails recipes:image_prompts IDS=...` produces a readable `prompts.md`, and Diana tries one prompt in ChatGPT.
- After the import: `identify app/assets/images/recipes/*.jpg` shows 700×700 files of roughly 60–120 KB.
- `bin/rails db:migrate` (existing DB) or `db:seed:replant` → the 5 test recipes have `image_url` set. Then `bin/dev`, search with ingredients that bring up those recipes, and check the photos on results, show and favourites, with the placeholder still shown for the rest.
- `bin/rubocop`, `bin/rails test`, `bin/brakeman` pass; `RAILS_ENV=production bin/rails assets:precompile` includes `recipes/*.jpg`.
