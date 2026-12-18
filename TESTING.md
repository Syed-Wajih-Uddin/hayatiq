# HayatIQ automated tests

Run everything (from any Command Prompt, with MongoDB running):

    run_all_tests.bat

Or one suite at a time:

| Suite | Folder | Command | Needs |
|---|---|---|---|
| Backend | `backend` | `npm test` | MongoDB running |
| AI service | `ai-service` | `python -m pytest tests -q` (inside `conda activate hayatiq`) | nothing for the logic tests; models + Tesseract for the API tests |
| Flutter app | `app` | `flutter test` | Flutter SDK |

The backend tests create and delete their own databases (`hayatiq_test_*`). **They never touch your real `hayatiq` database or the `uploads` folder.** The AI service is replaced by a fake one, e-mails are collected in memory, and rate limits are off, so you do not need Ollama, the Python service or Gmail running.
To use another MongoDB: `set TEST_MONGO_URI=mongodb://host:27017` before `npm test`.

## What the backend tests prove (85 tests, ~25 s)

* **Auth** - registration rules, duplicate e-mails, e-mail codes, 2FA (password alone gives no tokens; wrong / reused / forged codes fail; a challenge token cannot be used as an access token), refresh-token rotation and logout, lockout after 5 wrong passwords, code attempt limit, password reset/change, role checks, NoSQL-injection attempts, no secrets in responses.
* **Patient** - profile, donor settings, medicines (create, mark taken once, update, delete, owner-only), notifications.
* **AI proxy** - photo upload checks (real file signature, size, type), stored results and heat-maps, files served only to the owner or the treating doctor, lab reports and cached explanations, risk models, streaming chat with the profile taken from the database, red-flag events saved for analytics, clear 503 when the AI service is down.
* **Emergency** - hospital ranking (each factor tested on its own: distance, emergency dept, beds, crowd, department), inactive hospitals hidden, search widening, ambulances, SOS (e-mails the contact with a map link, stores the event).
* **Blood** - matching of banks and donors (radius, approval, compatibility, 90-day rest), notifications, bank responses, donor privacy, expiry, stock, approval gate.
* **Doctors and appointments** - directory, slots in Pakistan time, double-booking (including two patients clicking at once), status rules, record access only after accepting, AI summary without e-mail addresses, prescription -> medicine reminders, ratings.
* **Chat and video** - chat opens only after the doctor accepts, read receipts and unread counts, outsiders get nothing, one notification per conversation, read-only after the visit, private video room links that disappear after the visit, AI note draft (doctor only, no e-mail addresses sent to the AI).
* **Admin** - approval of doctors and blood banks, suspend/reactivate (tokens stop working immediately), hospital/ambulance/blood-bank management feeding straight into patient results, analytics.

## What the AI-service tests prove (48 logic tests, no models needed)

Red-flag triage (21 emergency phrasings, no false alarms on normal complaints, negation handled safely, self-harm never suppressed) and the lab-report reader (units, printed ranges, similar test names, critical values, sex-specific ranges).
With the models present, `tests/test_api.py` also checks all three image models, Grad-CAM, both risk models (the heart model direction), OCR, the assistant with the LLM stubbed, and the API key.

## What the Flutter tests cover

JSON parser, date/label helpers, result parsing, the login form, screening result, lab report screen (doctors cannot request AI explanations), emergency widgets, risk form, and a regression test for the doctor availability overflow on a 320 px phone.

## What automated tests cannot tell you

They do not replace a final run on your phone for: camera and GPS permissions, how the UI feels, real OCR on your own photos, the quality of Qwen's answers, and the accuracy of the models on real patients. Keep your manual demo rehearsal for those.
