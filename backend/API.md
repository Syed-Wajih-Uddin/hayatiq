# HayatIQ API reference (base: http://<laptop-ip>:5000/api)

Auth: `Authorization: Bearer <accessToken>`. Errors: `{ "message": "...", "code": "..." }`.
Streaming endpoints return NDJSON (one JSON object per line): events `token`, `emergency`, `sources`, `error`, `done`.

## Auth  (no token)
| POST | Path | Body | Notes |
|---|---|---|---|
| | /auth/register | email, password, name, role(patient\|doctor\|bloodbank), phone? + role fields | patient: dob, gender, bloodGroup. doctor: specialty, licenseNo, qualification, experienceYears, city. bloodbank: orgName, address, lat, lng, licenseNo. Sends email code. |
| | /auth/verify-email | email, code | |
| | /auth/resend-code | email, purpose(verify\|reset) | |
| | /auth/login | email, password | -> `{twoFactorRequired, challengeToken}` or tokens; 403 `EMAIL_NOT_VERIFIED` |
| | /auth/verify-2fa | challengeToken, code | -> `{accessToken, refreshToken, user}` |
| | /auth/refresh | refreshToken | rotates tokens |
| | /auth/logout | refreshToken | |
| | /auth/forgot-password, /auth/reset-password | email / email, code, newPassword | |
| POST | /auth/change-password (token) | currentPassword, newPassword | |
| GET | /auth/me (token) | | |
| PATCH | /auth/two-factor (token) | enabled | |
In dev (`EXPOSE_DEV_OTP=true`) responses include `devOtp`.

## Patient (role patient)
GET/PUT /patient/profile · GET /patient/timeline · GET/POST /patient/medications · PUT/DELETE /patient/medications/:id · POST /patient/medications/:id/taken {time}

## AI (role patient)
- POST /ai/screen/{skin|chest|eye}  multipart `file` -> prediction, risk_level, recommendation, warnings, heatmap_png_base64, imageUrl, heatmapUrl
- GET /ai/predictions?task=&limit= · GET /ai/predictions/:id
- POST /ai/risk/{diabetes|heart}  JSON inputs (all optional)
- POST /ai/reports  multipart `file` (image or PDF), optional `title` -> findings
- GET /ai/reports · GET /ai/reports/:id · POST /ai/reports/:id/explain (stream)
- POST /ai/chat  `{messages:[{role,content}]}` (stream; an `emergency` event means show the SOS card)
Files: GET /files/{images|heatmaps|reports}/:name (needs the Bearer header)

## Doctors
- GET /doctors?specialty=&city=&q=&page= · GET /doctors/specialties · GET /doctors/:id · GET /doctors/:id/slots?date=YYYY-MM-DD
- Doctor dashboard (role doctor): GET/PUT /doctor/profile (availability: [{day 0-6, start, end, slotMinutes}]) · GET /doctor/stats · GET /doctor/patients · GET /doctor/patients/:id/record · POST /doctor/patients/:id/summary (stream)

## Appointments
POST /appointments {doctorId, startAt(ISO), mode, reason} (patient) · GET /appointments?status=&upcoming=true · PATCH /appointments/:id/status {status: accepted|rejected|completed|cancelled, rejectReason?, doctorNote?, prescription?:[{medicine,dose,timesPerDay,days,instructions}]} · POST /appointments/:id/rate {rating}
Completing with a prescription auto-creates the patient's medication reminders.
- Chat (patient or doctor of the appointment; opens when the doctor accepts, read-only after completion): GET /appointments/:id/messages · POST /appointments/:id/messages {text} · GET /appointments/unread-counts
- Video visits: when the doctor accepts a `video` appointment the list returns `videoUrl` (private Jitsi room, only while accepted).
- Doctor: POST /appointments/:id/summary (stream) drafts a consultation note from the chat (AI).

## Emergency (role patient)
GET /emergency/hospitals?lat&lng&department=&maxKm= (ranked, with reasons) · GET /emergency/ambulances?lat&lng · POST /emergency/sos {lat,lng,department?,note?}

## Blood
- Patient: GET /blood/banks?lat&lng&group= · POST /blood/requests {bloodGroup, units, urgency, hospitalName, notes, contactPhone, lat, lng} · GET /blood/requests/mine · GET /blood/requests/:id · PATCH /blood/requests/:id/status {fulfilled|cancelled} · POST /blood/requests/:id/donor-respond
- Blood bank (role bloodbank, approved): GET /bloodbank/me · PUT /bloodbank/inventory {"A+":10,...} · GET /bloodbank/requests?status=open · POST /bloodbank/requests/:id/respond {status: available|partial|unavailable, unitsOffered, message} · GET /bloodbank/stats

## Notifications
GET /notifications · POST /notifications/read-all · PATCH /notifications/:id/read · POST/DELETE /notifications/fcm-token {token}
POST /appointments/:id/call-started (patient) -> {sent, message}: pushes "Patient is waiting" to the doctor, from 30 min before the visit

## Admin (role admin)
/admin/users (GET, PATCH :id/status) · /admin/doctors (GET ?status, POST :id/verify {decision, notes}) · /admin/bloodbanks (GET, POST, PUT :id, POST :id/review) · /admin/hospitals and /admin/ambulances (GET, POST, PUT :id, DELETE :id) · GET /admin/analytics?days=14
