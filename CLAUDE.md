# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

"Cook With Me" is a Rails 8.1 app (Le Wagon template) where a signed-in user picks the ingredients they have, gets up to 3 matching recipes, then cooks one step by step while chatting with an LLM assistant about the current step. Recipe data comes from TheMealDB plus hand-reviewed classification/repair files in `db/data/`.

Stack: PostgreSQL, Devise (every controller requires login via `ApplicationController`), Hotwire (Turbo + Stimulus via importmap, no Node build), Sprockets + SassC + Bootstrap 5 + Simple Form, `ruby_llm` (OpenAI, `gpt-4.1-mini`, key from `OPENAI_KEY` in `.env` loaded by dotenv). Solid Queue/Cache/Cable and Kamal are present from the Rails defaults.

## Commands

```bash
bin/setup                  # install gems, prepare DB, start server
bin/dev                    # rails server
bin/rails db:seed          # fetch all recipes from TheMealDB (network) + apply db/data imports + simple recipes
bin/rails recipes:check_simple  # validate db/data/simple_recipes.json without importing (errors, likely duplicates, stats)
bin/rails recipes:image_prompts IDS=test  # write ChatGPT photo prompts to tmp/recipe_images/prompts.md (omit IDS for all 220)
bin/rails recipes:import_images # resize photos from tmp/recipe_images/inbox/ into app/assets/images/recipes/ and link them
bin/ci                     # full CI: rubocop, bundler-audit, importmap audit, brakeman, tests, seed replant
bin/rails test             # all tests (Minitest, parallel)
bin/rails test test/models/recipe_test.rb:12   # single file / single test by line
bin/rubocop                # lint (db/, config/, test/, bin/ are excluded; max line length 120)
bin/brakeman --quiet --no-pager
```

Tests are currently generator stubs and `test/fixtures/` has no YAML fixtures, so `bin/rails test` exercises almost nothing.

## Architecture

**Domain flow** (`config/routes.rb`):
- `pages#home` → ingredient picker (`ingredient_search` Stimulus controller filters an in-page JSON list of ingredients) → `recipes#results` calls `RecipeMatcher`.
- `POST /recipes/:id/cook_sessions` creates a `CookSession` and redirects to the first `Instruction`. `instructions#show` is the step view with prev/next by `instruction_number`.
- `messages#create` (nested under cook session) saves the user message, replays the whole session's history into `RubyLLM.chat`, adds a system prompt + current recipe/step context, stores the assistant reply, and responds via `messages/create.turbo_stream.erb`. Each message is tied to an `instruction_id`. The LLM can call `app/tools/instruction_update_tool.rb` to adapt the current and later steps; adaptations are stored per session in `cook_sessions.adapted_instructions` (read steps through `CookSession#text_for`) and never change the shared recipe. The `proposed_change`/`accepted_at` columns are unused scaffolding.
- Leaving and returning: the navbar Home links (`home_link` helper) always go to the ingredient picker, whose picks (ingredients, meal type, servings) are saved in the browser's `sessionStorage` by `ingredient_search_controller`; the suggestions page also has a "Back to Ingredients" link. On a cooking step (`cooking_step?`) Home is a button that asks first, then `DELETE /work_session?keep_picks=1` ends the session and returns to the picker with its picks kept. The cooking page's "End Session" button (`DELETE /work_session`, `WorkSessionsController`) destroys the user's cook sessions and suggestion chats without marking anything cooked and redirects to `/?fresh=1`, which makes the picker clear its saved state. Finishing a recipe does the same via `session[:reset_picker]`, read once by `pages#home`.
- Native browser UI is replaced with app-styled versions: `confirm_dialog.js` sets `Turbo.config.forms.confirm`, so every `data-turbo-confirm` opens a `<dialog>` (optional `data-turbo-confirm-title`/`-button`/`-cancel` on the form or button); `dropdown_controller` wraps a `<select>` (kept hidden as the form value) in a styled button + listbox.
- Destroying a cook session marks the recipe `cooked: true` (that's what `recipes#index` lists as "recent recipes").

**Voice**: `voice_input_controller` records in the browser (ingredient picker and chat) and `TranscriptionsController` transcribes with `whisper-1` (set in `config/initializers/ruby_llm.rb`; **OpenAI shuts it down 2027-02-26**). Dictated chat text is sent by the user like typed text; spoken replies use the browser's `speechSynthesis`.

**Ingredient matching** (`app/services/recipe_matcher.rb`): only `recommendation_eligible` recipes, optionally filtered by `meal_types` (Postgres array). Each selected ingredient can satisfy at most one recipe ingredient: exact matches first (same id or same `equivalence_key`), then "related" matches (same `ingredient_family_id`, different equivalence key). Ingredients/recipes flagged `review_needed` never match via equivalence/family. Each ingredient has a `role` (protein 5, starch 3, produce/dairy 2, aromatic/seasoning 1, no role 1). Score = weight of matched ingredients (related matches × 0.75) − 0.5 × weight of missing non-pantry-staple ingredients; ties go to fewer missing, then more exact matches. For breakfast/lunch/dinner/"any", "filling" recipes (containing a protein or starch, and not a `dessert`/`condiment` dish role) always rank above non-filling ones. Pantry staples are trimmed to true basics (salt, pepper, water, oils, sugar, plain flour, butter). Weights and the staple list live in `RecipeMatcher` and `IngredientClassificationCheck`.

**Recipe data pipeline** — the key cross-cutting piece:
1. `db/seeds.rb` pulls recipes a–z from TheMealDB, creates `Recipe`/`Ingredient` (names downcased)/`Measurement`, and splits `strInstructions` into `Instruction` rows, cleaning them with `lib/instruction_cleanup_v1.rb` (strip numbering prefixes, drop standalone step markers) and `lib/reviewed_instruction_cleanup.rb`.
2. `RecipeDataImportService` (run at the end of seeds) applies `db/data/recipe_repairs.json` (new ingredients/recipe fixes), `ingredient_classification.csv` (families, equivalence keys, pantry staples, review flags, roles) and `recipe_classification.csv` (dish role, meal types, eligibility), in one transaction with validation.
3. `SimpleRecipeImportService` (run after step 2) upserts the ~220 hand-written everyday recipes in `db/data/simple_recipes.json` by `external_id` (prefixed `cwm-`, never a TheMealDB id). They are always `recommendation_eligible`, carry their own `dish_role`/`meal_types`, and get their photo from `app/assets/images/recipes/<external_id>.jpg` via `SimpleRecipeImages` (`image_url` is the relative asset path, or nil so `recipe_image_source` falls back to `recipe-placeholder.svg`). Photos are made by hand in ChatGPT from `recipes:image_prompts` and brought in with `recipes:import_images`; existing DBs pick them up via a migration calling `SimpleRecipeImages.sync!`. `SimpleRecipeValidator` rejects unknown ingredients, more than 6 non-staple ingredients, meal-sized mains without a protein/starch, and names already used by other recipes. New ingredients they need go in `recipe_repairs.json` `ingredients` + `ingredient_classification.csv`. Measurement/instruction syncing is shared via `RecipeContentSync`.
4. Existing databases receive the same changes through **data migrations** (e.g. `ImportRecipeData`, `CleanRecipeInstructions`, `ApplyReviewedInstructionEdits`, `ImportSimpleRecipes`) that no-op on an empty DB and are irreversible. When changing data cleanup, update both the seed path and add a migration for existing DBs.

`reviewed_instruction_edits.json` is keyed by TheMealDB `external_id`; each entry has a SHA-256 checksum of the instruction texts it was reviewed against plus `[row_count, prefix_length]` groups describing how to merge rows. Edits are skipped if the checksum doesn't match, and the migration also skips recipes whose continuation rows already have chat messages.

`rake recipes:export_classification` exports recipes to `db/recipe_classification_export.csv` for (offline) classification that feeds back into `db/data/`.

**Styles**: Le Wagon SCSS layout in `app/assets/stylesheets/` (`config/` for Bootstrap variables, colors, fonts; `components/` and `pages/` each with an `_index.scss` that must import new partials).
