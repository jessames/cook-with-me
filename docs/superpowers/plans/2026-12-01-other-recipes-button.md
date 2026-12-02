# "Show me other recipes" Button Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let users page through further sets of 3 recipe suggestions for the same ingredients, best matches first.

**Architecture:** `RecipeMatcher` takes a `set:` number and returns that slice of its full ranking, plus `more?`.
The set number travels in the URL (`set=N`) through the results page, recipe page, favourites redirects and the
Cooking Cat chat. There is no database change.

**Tech Stack:** Rails 8.1, Minitest, ERB, Turbo frames, Bootstrap/SCSS.

**Spec:** `docs/superpowers/specs/2026-12-01-other-recipes-button-design.md`

## Global Constraints

- Set size stays `RecipeMatcher::RESULT_LIMIT` (3). Set 1 = ranks 1–3, set 2 = ranks 4–6, and so on.
- The param name is `set`. It is parsed everywhere as `[params[:set].to_i, 1].max`.
- Exact copy:
  - Button: `↻ Show me other recipes`
  - End message: `That's all the recipes for these ingredients. Try adding a few more.`
  - Start-over link: `Start again from the best matches`
- `set: 1` must behave exactly as today, so existing tests keep passing unchanged.
- Rubocop max line length is 120.

## Review Focus

1. **A stale or hand-typed `set=99`**: the user should land on set 1, not on an empty "No matching recipes" page.
   This is pinned in Task 2.
2. **`set=0`, `set=-1` or `set=abc`**: these should behave like set 1. Pinned in Task 1 (matcher) and Task 2
   (controller).
3. **Exactly 3 matches**: there should be no button, only the end message, and no start-over link (we're already
   on set 1). Pinned in Task 2.
4. **Sending a chat message on set 2**: the cat's context must list the set-2 recipes, not set 1. The hidden
   `set` field must survive the form re-render after each message. Pinned in Task 3.
5. **Toggling a favourite on a recipe opened from set 2**: the redirect must keep `set=2`, so that Back still
   returns to set 2. Pinned in Task 3.

---

### Task 1: Matcher returns a given set and knows if more exist

**Files:**
- Modify: `app/services/recipe_matcher.rb`
- Modify: `app/models/suggestion_chat.rb`
- Test: `test/services/recipe_matcher_test.rb`

**Interfaces:**
- Produces:
  - `RecipeMatcher.new(ingredient_ids, meal_type: nil, set: 1)`
  - `#call → Array<Hash>`: at most 3 results for that set, and `[]` past the end.
  - `#more? → Boolean`
  - `SuggestionChat#suggestions(set: 1) → Array<Hash>`

- [ ] **Step 1: Write failing tests.** Add them to `RecipeMatcherTest`, using its existing `ing`/`recipe`/`names`
  helpers. Seven recipes each use chicken plus a different number of missing produce items, so the order is
  deterministic:

```ruby
def seven_recipes
  chicken = ing("chicken", role: "protein")
  7.times { |i| recipe("R#{i + 1}", chicken, *Array.new(i) { |j| ing("extra#{i}-#{j}", role: "produce") }) }
  [chicken]
end

test "later sets continue the ranking three at a time" do
  selected = seven_recipes
  assert_equal %w[R1 R2 R3], names(selected)
  assert_equal %w[R4 R5 R6], names(selected, set: 2)
  assert_equal %w[R7], names(selected, set: 3)
  assert_empty names(selected, set: 4)
end

test "more? is true until the last set" do
  ids = seven_recipes.map(&:id)
  assert RecipeMatcher.new(ids, set: 1).more?
  assert RecipeMatcher.new(ids, set: 2).more?
  assert_not RecipeMatcher.new(ids, set: 3).more?
end

test "a missing, zero or negative set means the first set" do
  selected = seven_recipes
  [nil, 0, -1, "abc"].each { |set| assert_equal %w[R1 R2 R3], names(selected, set:) }
end
```

- [ ] **Step 2: Run the tests and confirm they fail.** Run `bin/rails test test/services/recipe_matcher_test.rb`.
  Expected: an `ArgumentError` for the unknown keyword `set`.
- [ ] **Step 3: Implement.**
  - In `RecipeMatcher`, store `@set = [set.to_i, 1].max`.
  - Move the body of the current `call` into a memoized private `ranked`, which returns the full sorted list or
    `[]` when nothing is selected.
  - `call` → `ranked.slice((@set - 1) * RESULT_LIMIT, RESULT_LIMIT) || []`
  - `more?` → `ranked.size > @set * RESULT_LIMIT`
  - `SuggestionChat#suggestions(set: 1)` passes `set:` to the matcher.
- [ ] **Step 4: Run the tests and confirm they pass.** Run `bin/rails test test/services/recipe_matcher_test.rb`.
  Expected: all tests pass, including the existing ones.
- [ ] **Step 5: Commit.** Run `git commit -m "feat: RecipeMatcher returns later sets of suggestions"`.

### Task 2: Results page shows the button, the end message and set-aware links

**Files:**
- Modify: `app/controllers/recipes_controller.rb` (`results`)
- Modify: `app/views/recipes/results.html.erb`
- Create: `app/assets/stylesheets/pages/_recipe_results.scss` (only if spacing needs it), plus an import in
  `pages/_index.scss`
- Test: `test/controllers/recipes_controller_test.rb`

**Interfaces:**
- Consumes: `RecipeMatcher#call`, `#more?` (Task 1).
- Produces: `@set` (Integer) and `@more` (Boolean) for the results view. Recipe card links and the chat `chat_src`
  include `set: @set`.

- [ ] **Step 1: Write failing tests.** Replace the stub in `RecipesControllerTest`. Include
  `Devise::Test::IntegrationHelpers`. In `setup`, sign in a user, then create `chicken` and 7 eligible recipes
  (as in Task 1, with `meal_types: %w[dinner]` and `recommendation_eligible: true`). Use a helper
  `results(set: nil) = get results_recipes_path(ingredients: [@chicken.id], meal_type: "dinner", set:)`.

```ruby
test "first set links to the second" do
  results
  assert_select "a[href*='set=2']", text: /Show me other recipes/
  assert_select "a", text: /Start again/, count: 0
end

test "last set shows the end message and a way back to the best matches" do
  results(set: 3)
  assert_select "a", text: /Show me other recipes/, count: 0
  assert_match "That's all the recipes for these ingredients. Try adding a few more.", response.body
  assert_select "a:not([href*='set='])", text: /Start again from the best matches/
end

test "recipe cards keep the current set" do
  results(set: 2)
  assert_select "a[href*='set=2'] .card", count: 3
end

test "a set past the end goes back to the first set" do
  results(set: 9)
  assert_redirected_to results_recipes_path(ingredients: [@chicken.id], meal_type: "dinner")
end

test "a junk set is the first set" do
  results(set: "abc")
  assert_response :success
  assert_select "a[href*='set=2']", text: /Show me other recipes/
end

test "exactly three matches shows only the end message" do
  Recipe.where(name: %w[R4 R5 R6 R7]).update_all(recommendation_eligible: false)
  results
  assert_select "a", text: /Show me other recipes|Start again/, count: 0
  assert_match "That's all the recipes", response.body
end
```

- [ ] **Step 2: Run the tests and confirm they fail.** Run `bin/rails test test/controllers/recipes_controller_test.rb`.
  Expected: failures for the missing link and the missing redirect.
- [ ] **Step 3: Implement the controller.**
  - Set `@set = [params[:set].to_i, 1].max`.
  - Build one matcher with `set: @set`, then set `@results = matcher.call` and `@more = matcher.more?`.
  - If `@set > 1 && @results.empty?`, `redirect_to results_recipes_path(ingredients: params[:ingredients],
    meal_type: @meal_type)` and return. Do this before the chat lookup.
  - If the method grows past rubocop limits, extract a private `recipe_matcher(ingredient_ids)`.
- [ ] **Step 4: Implement the view.**
  - Add `set: @set` to the card `recipe_path` and to `suggestion_chat_messages_path(@suggestion_chat, set: @set)`.
  - Inside the `@results.any?` branch, after the row, add a centred block:
    - If `@more`, show `link_to "↻ Show me other recipes", results_recipes_path(ingredients: params[:ingredients],
      meal_type: @meal_type, set: @set + 1)` with class `recipe-secondary-button`.
    - Otherwise, show a `<p>` with the end message, plus, if `@set > 1`, a `link_to "Start again from the best
      matches"` pointing to the same path without `set`.
  - Add SCSS only if the block needs top margin or centring that Bootstrap utilities (`text-center mt-4`) can't
    give.
- [ ] **Step 5: Run the tests and confirm they pass.** Run `bin/rails test test/controllers/recipes_controller_test.rb`.
  Expected: PASS.
- [ ] **Step 6: Commit.** Run `git commit -m "feat: show me other recipes button on suggestions page"`.

### Task 3: Recipe page, favourites and Cooking Cat keep the set

**Files:**
- Modify: `app/views/recipes/show.html.erb`
- Modify: `app/controllers/favorites_controller.rb`
- Modify: `app/controllers/suggestion_messages_controller.rb`
- Modify: `app/views/messages/_form.html.erb`
- Test: `test/controllers/suggestion_messages_controller_test.rb`
- Test: `test/controllers/favorites_controller_test.rb`

**Interfaces:**
- Consumes: `SuggestionChat#suggestions(set:)` (Task 1). Results-page links carry `set` (Task 2).
- Produces: `@set` in `SuggestionMessagesController` (Integer). When `@set > 1`, the form posts `set`.

- [ ] **Step 1: Write failing tests.**
  - In `SuggestionMessagesControllerTest`, add 3 more eligible egg recipes, `"Egg 2"` to `"Egg 4"`, with 1, 2 and 3
    extra missing ingredients respectively, so that "Egg 4" ranks 4th.
  - Add a helper that captures the system prompt. The fake must respond to `add_message`, `with_tools`,
    `with_instructions` (recording its argument and returning self) and `ask` (returning `Struct.new(:content)`).
    Install it by swapping `RubyLLM.chat` the same way `with_failing_llm` does.

```ruby
test "on the second set the cat is told about the recipes on screen" do
  search [@egg]
  prompt = capturing_prompt do
    post suggestion_chat_messages_path(SuggestionChat.last),
         params: { set: 2, message: { content: "which?" } }, as: :turbo_stream
  end
  assert_match "Egg 4", prompt
  assert_no_match(/Recipe: Omelette/, prompt)
end

test "the chat form keeps the set" do
  search [@egg]
  get suggestion_chat_messages_path(SuggestionChat.last, set: 2)
  assert_select "input[type=hidden][name=set][value='2']"
end

test "recipe page back link keeps the set" do
  get recipe_path(@recipe, ingredients: [@egg.id], meal_type: "any", set: 2)
  assert_select "a[href*='set=2']", text: /Back to Suggestions/
end
```

  - In `favorites_controller_test.rb`: `post recipe_favorites_path(recipe, ingredients: [id], meal_type: "any",
    set: 2)` and assert that `response.location` includes `set=2`. The file is a stub: add
    `Devise::Test::IntegrationHelpers`, plus a setup that signs in a user and creates one recipe.
- [ ] **Step 2: Run the tests and confirm they fail.** Run `bin/rails test test/controllers`.
  Expected: the new tests fail.
- [ ] **Step 3: Implement.**
  - `SuggestionMessagesController#set_chat`: add `@set = [params[:set].to_i, 1].max`.
  - In `search_context`, call `@suggestion_chat.suggestions(set: @set)` and change the label to
    `"Suggested recipes currently on screen:"`.
  - `_form.html.erb`: add `<%= hidden_field_tag :set, @set if @set.to_i > 1 %>`, placed outside the
    `@instruction`/`@recipe` branch.
  - `show.html.erb`: add `set: params[:set]` to the Back link, both favourite buttons and `chat_src`. The cook
    sessions button is unchanged.
  - `FavoritesController`: add `set: params[:set]` to all three `recipe_path` redirects. To keep the lines under
    120 characters, extract a private `back_to_recipe_path` that builds it once.
- [ ] **Step 4: Run all tests and lint.** Run `bin/rails test && bin/rubocop`. Expected: 0 failures and no offenses.
- [ ] **Step 5: Commit.** Run `git commit -m "feat: keep suggestion set across recipe page, favourites and chat"`.

### Task 4: End-to-end check

- [ ] **Step 1:** Start the app with `bin/dev` (needs a seeded DB) and walk through it in Playwright:
  1. Search a single common ingredient (e.g. chicken) for dinner.
  2. Click "Show me other recipes" until the end message appears, then click "Start again". You should be back
     on set 1.
  3. On set 2, open a recipe. "← Back to Suggestions" should return to the same 3 recipes.
  4. Toggle a favourite. The set should be kept.
  5. Ask Cooking Cat "which of these is quickest?" on set 2. It should name set-2 recipes.
  6. Search with new ingredients from home. Results should start at set 1.
- [ ] **Step 2:** Run `bin/ci`. Expected: it passes.
