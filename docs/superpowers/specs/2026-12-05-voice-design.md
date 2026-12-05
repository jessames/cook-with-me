# Voice for Cook With Me (design)

## Context
Cooks should be able to talk to the app instead of typing: dictate to Cooking Cat, optionally hear replies, and speak their ingredients on the picker before getting recipe suggestions.

**Goals:** voice input on the chat and the picker; spoken replies with an on/off toggle; typing keeps working unchanged.
**Not included:** hands-free commands, always-on listening, OpenAI text-to-speech, storing audio.

## Approaches (spoken replies)
- **Browser `speechSynthesis` (chosen):** free, instant, no server code; voice is more robotic and varies by device.
- **OpenAI via `RubyLLM.speak`:** more natural; costs per reply, slower start, uses a server thread, iOS autoplay risk.

Transcription uses `whisper-1` (chosen). **It shuts down 26 Feb 2027**; the model name lives in one config line so it can be switched to `gpt-transcribe`.

## Behaviour (items marked * are my calls, change any)
- Mic button: tap to record, tap to stop. *Recording stops itself after 60 seconds.
- *Chat: the transcript fills the input for review; the cook taps send. A mishearing therefore can't adapt a recipe step on its own.
- *The toggle controls spoken replies only; it is off by default and remembered on the device. The mic is always available and does nothing until tapped.
- *Only newly arrived replies are read, not history. Speech stops on toggle off, mic start, modal close and page change.
- A dictated request, once sent, goes through the same path as a typed one, so substitutions update the recipe's instructions and ingredients the same way.
- The chat is shared, so this appears on the cooking, suggestions and recipe pages.
- Picker: names that match an ingredient (allowing singular/plural) are added at once; longest name wins ("cream cheese" over "cheese"). Words with no match are listed so the cook can search for them. Added items can be removed as usual.
- Errors (mic denied, unsupported browser, failed transcription) show a short message; typing still works. Unsupported browsers don't show the buttons.

## Build

**Server**
- `config/initializers/ruby_llm.rb`: `config.default_transcription_model = "whisper-1"`.
- `config/routes.rb`: `resources :transcriptions, only: :create`.
- New `app/controllers/transcriptions_controller.rb`: login required (inherited), reject missing, non-audio or oversized (*5 MB) uploads, `rate_limit`, call `RubyLLM.transcribe(upload, language: "en")` (*English only), return `{ text: }` as JSON, return an error status on provider or network failure. The key stays server side.

**Browser** (controllers register automatically through importmap)
- New `app/javascript/controllers/voice_input_controller.js`: `MediaRecorder`, upload with the CSRF token, file extension matching the recorded type (`.webm` / `.mp4`), releases the mic on `disconnect` and `hidden.bs.modal`, dispatches a `transcribed` event. Used by both chat and picker.
- New `app/javascript/controllers/speech_controller.js`: toggle (`localStorage`), reads the text of each new assistant bubble, and primes speech on a tap so iPhones allow it.
- `app/views/messages/index.html.erb`: attach both controllers to `.chat-panel` (the form is replaced after every message, so they must sit outside it); add the toggle.
- `app/views/messages/_form.html.erb`: mic button.
- `app/views/pages/home.html.erb` and `ingredient_search_controller.js`: mic button; a handler that matches the transcript against the in-page ingredient list and reuses `renderSelected()` and `save()`.
- `app/assets/stylesheets/application.scss`: mic and toggle styles beside `.chat-send-button`.

## Verification
- Controller test for `/transcriptions` with `RubyLLM.transcribe` stubbed (success, bad file, provider error, signed out).
- System tests with stubbed `MediaRecorder`, `getUserMedia` and `speechSynthesis`, reusing `test/support/chat_test_helpers.rb`: dictation fills the input, ingredients get added, toggle controls speech.
- `bin/rails test`, the chat system tests, `bin/rubocop`, `bin/brakeman`.
- Manual check with a real mic on `localhost`, then on a phone over HTTPS (the mic is blocked on plain HTTP over a LAN address).

## After approval
Save this as `docs/superpowers/specs/2026-12-05-voice-design.md`, then write the implementation plan (superpowers:writing-plans).

## Added: mid-cook changes visible on the recipe page
The recipe page opened from a cooking step ("Back to Recipe Page") shows that session's adapted ingredients and steps, for typed and spoken requests alike. Chat, favoriting and "Cook With Me" on that page keep using the same adapted version.
