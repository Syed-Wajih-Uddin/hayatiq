# HayatIQ automated tests

**Total: 91 backend tests, 48 AI-service logic tests (+20 API tests when the models are present) and 49 Flutter tests.**

Run everything (from any Command Prompt, with MongoDB running):

```
run_all_tests.bat
```

Or one suite at a time:

| Suite | Folder | Command | Needs |
|---|---|---|---|
| Backend | `backend` | `npm test` | MongoDB running |
| Backend (quick) | `backend` | `npm run test:unit` | nothing |
| AI service | `ai-service` | `python -m pytest tests -q` (inside `conda activate hayatiq`) | nothing for the logic tests; models and Tesseract for the API tests |
| Flutter app | `app` | `flutter test` | Flutter SDK |

The backend tests create and delete their own databases (`hayatiq_test_*`). They never touch your real `hayatiq` database or the uploads folder. The AI service is replaced by a fake one, emails are collected in memory, and rate limits are off, so you do not need Ollama, the Python service or Gmail running. To use another MongoDB, set `TEST_MONGO_URI=mongodb://host:27017` before `npm test`.

## What the backend tests prove (91 tests)

| Area | Tests |
|---|---|
| Auth | 11 |
| Appointments | 12 |
| Blood | 11 |
| AI proxy | 9 |
| Emergency | 9 |
| Chat and video | 8 |
| Admin | 7 |
| General API | 7 |
| Patient | 6 |
| Push notifications | 6 |
| Business rules | 5 |

- **Auth:** registration rules, duplicate emails, email codes, two-step login (a password alone gives no tokens; wrong, reused or forged codes fail; a challenge token cannot be used as an access token), refresh-token rotation and logout, lockout after 5 wrong passwords, code attempt limit, password reset and change, role checks, NoSQL-injection attempts, no secrets in responses.
- **Patient:** profile, donor settings, medicines (create, mark taken once, update, delete, owner only), notifications.
- **AI proxy:** photo upload checks (real file signature, size, type), stored results and heatmaps, files served only to the owner or the treating doctor, lab reports and cached explanations, risk models, streaming chat with the profile taken from the database, red-flag events saved for analytics, a clear 503 error when the AI service is down.
- **Emergency:** hospital ranking (each factor tested on its own: distance, emergency department, beds, crowd, department), inactive hospitals hidden, search widening, ambulances, SOS (emails the contact with a map link and stores the event).
- **Blood:** matching of banks and donors (radius, approval, compatibility, 90-day rest), notifications, bank responses, donor privacy, expiry, stock, approval gate.
- **Doctors and appointments:** directory, slots in Pakistan time, double booking (including two patients booking at the same moment), status rules, record access only after accepting, AI summary without email addresses, prescription to medicine reminders, ratings.
- **Chat and video:** chat opens only after the doctor accepts, read receipts and unread counts, outsiders get nothing, one notification per conversation, read-only after the visit, private video room links that disappear after the visit, AI note draft (doctor only, no email addresses sent to the AI).
- **Push notifications:** a phone is linked to whoever signed in last and can be removed; starting a video call rings the doctor without naming the patient; ringing again pushes again but is listed once; only the patient of an accepted video visit can ring, and not far outside the appointment time; a missing phone, an expired phone token or Firebase being down is reported as "not alerted".
- **Admin:** approval of doctors and blood banks, suspend and reactivate (tokens stop working immediately), hospital, ambulance and blood bank management feeding straight into patient results, analytics.

## What the AI-service tests prove

**48 logic tests, no models needed:** red-flag triage (21 emergency phrasings, no false alarms on normal complaints, negation handled safely, self-harm never suppressed) and the lab report reader (units, printed ranges, similar test names, critical values, male and female ranges).

**20 API tests, with the models present** (`tests/test_api.py`): all three image models, Grad-CAM, both risk models (including the heart model direction), OCR, the assistant with the language model stubbed, and the API key.

## What the Flutter tests cover (49 tests)

| File | Tests | Covers |
|---|---|---|
| `alarm_plan_test.dart` | 9 | Medicine alarms: daily repeats, exact number of doses, end dates, doses already taken, ringing like a clock, appointment reminders 10 minutes before, doses after midnight, the phone's alarm limit |
| `helpers_test.dart` | 16 | Dates and times, labels and colours, error messages, server address, screening result parsing, upload file types |
| `widgets_test.dart` | 10 | Login form, screening result, lab report screen (doctors cannot request AI explanations), emergency widgets, hospital card, risk form, and a regression test for the doctor availability screen on a narrow 320 px phone |
| `mini_json_test.dart` | 8 | JSON parser, including the lines the AI service streams |
| `ui_test.dart` | 6 | No emojis in the app or in server text (Urdu kept), and sign-in, screening and shared components fitting a small phone with large text |

## What automated tests cannot tell you

They do not replace a final run on a phone for: camera and GPS permissions, how the interface feels, real OCR on your own photos, the quality of Qwen's answers, and the accuracy of the models on real patients. Keep a manual demo rehearsal for those.
