# Simple Recipe Images Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the 220 `cwm-` simple recipes real photos. Diana makes them by hand in ChatGPT from prompts we generate, and we import them as committed assets.

**Architecture:** One small module, `SimpleRecipeImages`, knows where image files live and which `image_url` a recipe should get. A prompt builder writes a Markdown file of ChatGPT prompts from `simple_recipes.json`. An importer resizes the downloaded files into `app/assets/images/recipes/<external_id>.jpg`. The seed import, a data migration and the import rake task all set `image_url` through `SimpleRecipeImages`. Views keep using `recipe_image_source`.

**Tech Stack:** Rails 8.1, Minitest, `image_processing` 1.14 with `ImageProcessing::MiniMagick` (ImageMagick `magick` is installed locally), Sprockets assets.

**Spec:** `docs/superpowers/specs/2026-11-30-simple-recipe-images-design.md`

## Global Constraints

- Images go to `app/assets/images/recipes/<external_id>.jpg` as 700×700 JPGs at quality 82.
- `image_url` for a simple recipe is `"recipes/<external_id>.jpg"` when that file exists, otherwise `nil` (the placeholder is shown).
- Inbox folder: `tmp/recipe_images/inbox/`. Prompt file: `tmp/recipe_images/prompts.md`. Neither is committed (`tmp/` is already gitignored).
- Accepted inbox extensions: `.png .jpg .jpeg .webp`, case-insensitive.
- Test set (5 varied recipes): `cwm-001` (breakfast), `cwm-054` (soup), `cwm-133` (dinner main), `cwm-208` (dessert), `cwm-031` (snack).
- Data migrations do nothing on an empty DB and are irreversible (CLAUDE.md).
- No network or API calls. Rubocop max line length is 120.

## Review Focus

1. Browser download names like `cwm-001 (1).png` or `CWM-001.PNG`: the id should still be read as `cwm-001`. (Task 3 test.)
2. Non-square ChatGPT output (1024×1536 portrait): centre-cropped to 700×700, not squashed. (Task 3 test.)
3. An inbox file whose id isn't in `simple_recipes.json` (typo `cwm-2001`): skipped with a warning, nothing written. (Task 3 test.)
4. The inbox folder is missing or empty: the task prints how to use it instead of crashing. (Task 3 test.)
5. A recipe with no image file after seeding still gets `image_url: nil`, not a broken asset path that raises in production. (Task 1 test.)

---

### Task 1: `SimpleRecipeImages` + seed wiring + migration + views

**Files:**
- Create: `app/services/simple_recipe_images.rb`
- Modify: `app/services/simple_recipe_import_service.rb:36` (`image_url: nil` → `SimpleRecipeImages.image_url_for(external_id)`)
- Create: `db/migrate/20261130120000_attach_simple_recipe_images.rb`
- Modify: `app/helpers/application_helper.rb` (comment only: the placeholder is now the fallback for recipes without a photo yet)
- Modify: `app/views/recipes/results.html.erb:31`, `app/views/favorites/index.html.erb:18` (add `loading: "lazy"`; leave the `recipes/show` hero image eager)
- Create: `app/assets/images/recipes/.keep`
- Test: `test/services/simple_recipe_images_test.rb`, `test/services/simple_recipe_import_service_test.rb`

**Interfaces:**
- Produces:
  - `SimpleRecipeImages::DIR` → `Rails.root.join("app/assets/images/recipes")`
  - `SimpleRecipeImages.path_for(external_id) -> Pathname` (`DIR/<id>.jpg`)
  - `SimpleRecipeImages.image_url_for(external_id) -> String | nil` (`"recipes/<id>.jpg"` if the file exists)
  - `SimpleRecipeImages.sync!(external_ids = nil) -> Integer`: updates `image_url` on `cwm-%` recipes (limited to `external_ids` when given) and returns how many changed.
  - All of these take an optional `dir:` keyword (default `DIR`) so tests can use a tmpdir.

- [ ] **Step 1: Write failing tests** in `test/services/simple_recipe_images_test.rb` using `Dir.mktmpdir` as `dir:`:
  - `image_url_for` returns `"recipes/cwm-001.jpg"` when `cwm-001.jpg` exists and `nil` when it doesn't.
  - `sync!` sets `image_url` for a `cwm-001` recipe with a file, sets it to `nil` for a `cwm-002` recipe without one, leaves a TheMealDB recipe (`external_id: "52772"`, `image_url: "https://www.themealdb.com/x.jpg"`) untouched, and returns `2` the first time and `0` on a second run.
  - `sync!(["cwm-001"], dir:)` doesn't touch `cwm-002`.

  In `simple_recipe_import_service_test.rb`, keep the existing `assert_nil recipe.image_url`: no `cwm-001.jpg` exists in the repo yet, so it still covers Review Focus 5. Stub `SimpleRecipeImages.stub(:image_url_for, "recipes/cwm-001.jpg")` and add a test that the import stores that value.

- [ ] **Step 2: Run** `bin/rails test test/services/simple_recipe_images_test.rb test/services/simple_recipe_import_service_test.rb`. Expected: FAIL with `uninitialized constant SimpleRecipeImages`.

- [ ] **Step 3: Implement** the module (a `module_function` module), the one-line import-service change, and the migration. The migration's `up` does nothing (with `say`) when `Recipe.none?`; otherwise it calls `SimpleRecipeImages.sync!` and `say`s the count. `down` raises `ActiveRecord::IrreversibleMigration`. Add the `.keep` and the view and comment edits.

- [ ] **Step 4: Run** the same tests, then `bin/rails db:migrate`. Expected: tests PASS; the migration prints `0` updated (no images yet); `db/schema.rb` changes only its version.

- [ ] **Step 5: Commit** `feat: wire simple recipe images through SimpleRecipeImages` (include the spec doc `docs/superpowers/specs/2026-11-30-simple-recipe-images-design.md` and this plan).

### Task 2: Prompt file (`recipes:image_prompts`)

**Files:**
- Create: `app/services/recipe_image_prompts.rb`
- Create: `lib/tasks/recipe_images.rake`
- Test: `test/services/recipe_image_prompts_test.rb`

**Interfaces:**
- Produces:
  - `RecipeImagePrompts.new(recipes)`, where `recipes` is the parsed array from `SimpleRecipeImportService.new.recipes`
  - `#prompt_for(recipe_hash) -> String`
  - `#markdown(ids: nil) -> String`: the whole file; `ids` limits and orders it
  - `RecipeImagePrompts::HIDDEN_INGREDIENTS`: frozen array, exactly `["salt", "black pepper", "pepper", "water", "cold water", "warm water", "oil", "olive oil", "extra virgin olive oil", "vegetable oil", "sunflower oil", "sugar", "flour", "plain flour", "all purpose flour", "baking powder", "butter", "unsalted butter"]`
  - `RecipeImagePrompts::STYLE`: the style block, exact copy below
- Rake: `bin/rails recipes:image_prompts` writes `tmp/recipe_images/prompts.md` (creating the folders, `inbox/` included) and prints the path. `IDS=test` expands to the five test-set ids; `IDS=cwm-001,cwm-002` gives a list. Unknown ids abort with their names listed.

Exact `STYLE` copy:
> For every dish I send, create one realistic, square food photograph of a home-cooked dish, plated on a simple plate or bowl on a light wooden table, natural daylight, shallow depth of field, shot from slightly above, the dish fills the frame. No text, no hands, no people, no logos. Show only the ingredients listed.

`prompt_for` format (one paragraph):
`Square realistic food photo of "<name>": <visible ingredient names joined with ", ">. <last instruction>. Natural daylight, simple plate, light wooden table, no text.`

`markdown` layout: an `# Recipe image prompts` title, then a **How to use** list (paste the style block at the start of each new chat; start a new chat every 15–20 images; attach a photo you like as a style reference; save each image as `cwm-XXX.png` into `tmp/recipe_images/inbox/`; then run `bin/rails recipes:import_images`), then the style block in a fenced block, then for each recipe a `## cwm-001 — Cheesy Scrambled Eggs on Toast` heading followed by its prompt in a fenced block (so it's easy to copy).

- [ ] **Step 1: Write failing tests:**
  - for the fixture `entry` (name "Zz Eggs on Toast", ingredients eggs, bread, salt, last step "Serve the eggs on the toast."), `prompt_for` includes `"Zz Eggs on Toast"`, `"eggs"`, `"bread"` and `"Serve the eggs on the toast."`, and does not include `"salt"`
  - `markdown(ids: ["cwm-002", "cwm-001"])` contains `## cwm-002` before `## cwm-001`, and no other recipe headings
  - `markdown` contains `RecipeImagePrompts::STYLE` and `tmp/recipe_images/inbox/`

  Also add a test that runs on the real `db/data/simple_recipes.json`: `markdown` has 220 `## cwm-` headings.

- [ ] **Step 2: Run** `bin/rails test test/services/recipe_image_prompts_test.rb`. Expected: FAIL, uninitialized constant.

- [ ] **Step 3: Implement** the class and the rake task.

- [ ] **Step 4: Run** the tests (expected: PASS), then `bin/rails recipes:image_prompts IDS=test` and `head -40 tmp/recipe_images/prompts.md`. Expected: 5 sections in test-set order, and the prompts read naturally.

- [ ] **Step 5: Commit** `feat: generate ChatGPT prompts for simple recipe images`.

### Task 3: Import (`recipes:import_images`)

**Files:**
- Create: `app/services/recipe_image_importer.rb`
- Modify: `lib/tasks/recipe_images.rake`
- Test: `test/services/recipe_image_importer_test.rb` (generate PNG fixtures in the test with `MiniMagick` or `ImageProcessing`, into a tmpdir; no binary fixtures committed)

**Interfaces:**
- Consumes: `SimpleRecipeImages.path_for`, `SimpleRecipeImages.sync!` (Task 1)
- Produces:
  - `RecipeImageImporter.new(inbox:, known_ids:, dir: SimpleRecipeImages::DIR)`
  - `#call -> { imported: [ids], skipped: [[filename, reason]], missing: [ids] }`
  - `RecipeImageImporter.id_from(filename) -> String | nil`: case-insensitive `/cwm-\d{3}/`, returned downcased
- Rake: `bin/rails recipes:import_images` runs the importer with `known_ids` from the JSON, then `SimpleRecipeImages.sync!(imported)`. It prints the counts imported and skipped (with reasons), lists the missing ids, and reminds Diana to commit `app/assets/images/recipes/` and, for the final batch, to add a migration that calls `SimpleRecipeImages.sync!` so other databases pick up the images.

- [ ] **Step 1: Write failing tests:**
  - `id_from("cwm-001 (1).png") == "cwm-001"`, `id_from("CWM-014.PNG") == "cwm-014"`, `id_from("photo.png")` is nil
  - a 1024×1536 PNG named `cwm-001.png` becomes `cwm-001.jpg` in `dir`, 700×700 (check with `MiniMagick::Image.open`), type JPEG, and `imported == ["cwm-001"]`
  - `cwm-999.png` with `known_ids: ["cwm-001"]` gives `skipped` with reason `"unknown recipe id"`, and nothing is written
  - `notes.txt` is skipped with reason `"not an image"`
  - running again with a new `cwm-001.png` overwrites the existing jpg
  - a missing inbox dir returns empty `imported`, and `missing` equals all `known_ids`, without raising
  - `missing` lists the known ids that have no jpg in `dir` after the run

- [ ] **Step 2: Run** `bin/rails test test/services/recipe_image_importer_test.rb`. Expected: FAIL, uninitialized constant.

- [ ] **Step 3: Implement.** Use `ImageProcessing::MiniMagick.source(file).resize_to_fill(700, 700, gravity: "center").convert("jpg").saver(quality: 82, strip: true).call(destination: path)`. If two inbox files map to the same id, the newest by mtime wins.

- [ ] **Step 4: Run** the tests (expected: PASS), then the whole suite: `bin/rails test`, `bin/rubocop`, `bin/brakeman --quiet --no-pager`. Expected: all green.

- [ ] **Step 5: Commit** `feat: import hand-made simple recipe images`.

### Task 4: Docs + test-set checkpoint

**Files:**
- Modify: `CLAUDE.md` (Commands: `recipes:image_prompts`, `recipes:import_images`; pipeline step 3: simple recipes get `image_url` from `app/assets/images/recipes/` via `SimpleRecipeImages`, and the placeholder is the fallback)

- [ ] **Step 1:** Update CLAUDE.md and commit `docs: document simple recipe image workflow`.
- [ ] **Step 2:** Run `bin/rails recipes:image_prompts IDS=test` and hand Diana `tmp/recipe_images/prompts.md`. **Stop here** until she has saved her 5 images to the inbox.
- [ ] **Step 3:** Run `bin/rails recipes:import_images`. Expected: `5 imported`, and `identify app/assets/images/recipes/*.jpg` shows 700x700 files of roughly 60–120 KB.
- [ ] **Step 4:** With `bin/dev` running, search eggs + bread (brings up `cwm-001`) and check the photo on the results, show and favourites pages next to TheMealDB photos. Also check that `RAILS_ENV=production SECRET_KEY_BASE=dummy bin/rails assets:precompile` lists `recipes/cwm-001-*.jpg`, then `bin/rails assets:clobber`.
- [ ] **Step 5:** Diana decides whether the style is right or needs tweaks (edit `STYLE` and regenerate). Commit the 5 jpgs: `feat: add first 5 simple recipe photos`.
