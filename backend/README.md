# HayatIQ Backend (Node.js + Express + MongoDB)

The REST API for the HayatIQ app. It handles login and roles, health records, appointments, chat, emergencies, the blood network and notifications, and calls the Python AI service for model results.

## Requirements

- Node.js 22 or newer
- MongoDB running locally (the `MongoDB` Windows service, or `mongod`)
- The HayatIQ AI service and Ollama, for AI features (see `../ai-service`)

## Setup

```
cd backend
npm install
copy .env.example .env
```
(On macOS or Linux, use `cp` instead of `copy`.)

Open `.env` and set the three secrets. Generate each one with:
```
node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"
```
Never commit `.env`. It is listed in `.gitignore`.

Create the admin account and demo data:
```
npm run seed
```

## Run

```
npm run dev
```
You should see:
```
MongoDB connected: hayatiq
HayatIQ API on port 5000
   Use on your phone: http://192.168.x.x:5000/api
```
Put that "Use on your phone" address in the app's `lib/core/config.dart`.

Check it in a browser: `http://localhost:5000/api/health` should return `"status":"ok"`.

If the server stops with "Cannot connect to MongoDB", start MongoDB first. The server does not open port 5000 without a database.

**Phone cannot connect?** Allow the port through Windows Firewall (run once, as administrator):
```
netsh advfirewall firewall add rule name="HayatIQ API" dir=in action=allow protocol=TCP localport=5000
```

## Demo accounts (created by `npm run seed`)

| Role | Email | Password |
|---|---|---|
| Admin | `ADMIN_EMAIL` from `.env` | `ADMIN_PASSWORD` from `.env` |
| Doctor | doctor@demo.hayatiq, doctor2@demo.hayatiq | Demo#12345 |
| Blood bank | bloodbank@demo.hayatiq | Demo#12345 |

Patients register in the app. The demo hospitals, ambulances and blood banks are fictional; replace them with real records from the admin panel. These demo passwords are for local testing only. Change them before running the server anywhere public.

## Email codes and two-step login

| Setting | Behaviour |
|---|---|
| `EMAIL_MODE=console` | Codes are printed in the terminal. With `EXPOSE_DEV_OTP=true` they are also returned in the API response, for testing without email. |
| `EMAIL_MODE=smtp` | Real email. Use a Gmail address with an App Password, and set `EXPOSE_DEV_OTP=false`. |

## Push notifications (optional)

Set `FIREBASE_SERVICE_ACCOUNT` in `.env` to the path of your Firebase service-account JSON file, then check it with:
```
npm run check-push
```
Keep that file **outside** the project folder. Without it, notifications still appear in the app's notification list.

## Tests

```
npm test            91 end-to-end tests (needs MongoDB; uses temporary hayatiq_test_* databases)
npm run test:unit   tests that need no database
```

## Other scripts

| Command | Purpose |
|---|---|
| `npm start` | Run without auto-restart |
| `npm run reset-admin` | Reset the admin account from `.env` |
| `npm run check-push` | Test the Firebase push setup |

## Security

- Passwords are hashed with bcrypt; email codes and refresh tokens are stored only as hashes.
- Access tokens last 1 hour; refresh tokens last 30 days and change after every use.
- Accounts lock for 15 minutes after 5 wrong passwords.
- Every route checks the user's role, and all input is validated with Zod.
- Uploaded images and reports are served only through `/api/files/...` to the patient, a doctor with an accepted visit, or an admin.

## API

See [API.md](API.md) for every endpoint.
