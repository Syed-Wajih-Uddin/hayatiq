# HayatIQ

**Where Every Health Signal Tells a Story**

HayatIQ is an AI-powered healthcare app for Android. It brings patients, doctors, blood banks and administrators together in one place: AI screening of medical images, plain-language lab reports, a safe health assistant, video visits, medicine alarms, emergency help and blood matching.

> HayatIQ is a screening and information tool. It does not give a medical diagnosis. Every AI result advises the patient to see a qualified doctor.

## Features

| Module | What it does |
|---|---|
| Image screening | Skin lesions, chest X-ray and diabetic eye disease, with a risk level and a Grad-CAM heatmap |
| Lab report reader | Reads a photo or PDF with OCR and marks each value as low, normal or high |
| Health assistant | Emergency rules run first, then a local LLM answers using trusted health notes (RAG) |
| Risk check | Diabetes and heart disease risk from simple health values |
| Telemedicine | Booking, chat, Jitsi video visits, doctor alert when the patient joins, digital prescriptions |
| Medicine alarms | Ring like a clock, even offline, until the patient taps Stop |
| Emergency | SOS alert, hospitals ranked by distance, beds, departments and crowd, nearby ambulances |
| Blood network | Finds compatible blood banks and donors |
| Admin panel | Approves doctors and blood banks, manages hospitals and ambulances |

Four roles share one app: **patient, doctor, blood bank and admin**.

## Architecture

```
Flutter app  --REST-->  Node.js + Express API  --> MongoDB
                              |                --> Firebase Cloud Messaging (push)
                              |                --> Email (codes, SOS)
                              v
                   FastAPI AI service (local only)
                   PyTorch models, Tesseract OCR, scikit-learn,
                   ChromaDB + nomic-embed-text, Qwen3 4B via Ollama
```

The AI service runs on the same machine as the backend, so medical images and chats are not sent to a cloud AI service.

## AI results (held-out test data)

| Model | Algorithm | Dataset | Accuracy | AUC |
|---|---|---|---|---|
| Skin lesions (7 classes) | EfficientNet-B2 | HAM10000 | 81.5% | 0.947 |
| Chest X-ray (2 classes) | EfficientNet-B0 | Kermany | 90.7% | 0.983 |
| Diabetic retinopathy (5 grades) | EfficientNet-B2 | APTOS 2019 | 83.3% | 0.919 |
| Diabetes risk | Logistic regression | Pima | n/a | 0.812 |
| Heart risk | Random forest | Cleveland | n/a | 0.876 |

Known limits: melanoma recall is 53%, and the chest model was trained on children's X-rays.

## Project structure

```
hayatiq/
  app/          Flutter mobile app
  backend/      Node.js + Express REST API
  ai-service/   Python FastAPI service with the trained models
```

## Run it locally

**Requirements:** Flutter, Node.js 22+, Python with Conda, MongoDB, Ollama, Tesseract OCR, an Android phone.

**1. AI service (port 8000)**
```bash
ollama pull qwen3:4b-instruct-2507-q4_K_M
ollama pull nomic-embed-text
cd ai-service
pip install -r requirements.txt   # install PyTorch first
python ingest_kb.py
uvicorn main:app --host 127.0.0.1 --port 8000
```

**2. Backend (port 5000)**
```bash
cd backend
cp .env.example .env    # then fill in your own values
npm install
npm run seed
npm run dev
```
Check it at `http://localhost:5000/api/health`.

**3. Mobile app**

Set `baseUrl` in `app/lib/core/config.dart` to the address the backend prints ("Use on your phone"), then:
```bash
cd app
flutter pub get
flutter run
```
The phone and laptop must be on the same network.

Push notifications need your own Firebase project and service-account key. The key path goes in `backend/.env` and must never be committed.

## Datasets and references

- Tschandl et al., HAM10000, Scientific Data 5, 180161 (2018)
- Kermany et al., Cell 172(5), 1122-1131 (2018)
- APTOS 2019 Blindness Detection (Kaggle)
- Tan and Le, EfficientNet, ICML 2019
- Selvaraju et al., Grad-CAM, ICCV 2017
- Lewis et al., Retrieval-Augmented Generation, NeurIPS 2020
