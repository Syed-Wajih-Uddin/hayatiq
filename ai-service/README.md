# HayatIQ AI Service (FastAPI)

## Setup (Anaconda Prompt)
    conda activate hayatiq
    cd C:\MAD\hayatiq\ai-service
    pip install -r requirements.txt          (torch/torchvision are already installed)
    copy .env.example .env

Models must be unzipped into models\skin, models\chest, models\eye, models\risk.

## Build the assistant's knowledge base (once)
    ollama pull nomic-embed-text
    python ingest_kb.py
Add more .md/.txt files (MedlinePlus, WHO fact sheets) to `knowledge\` and run it again.

## Run
    uvicorn main:app --host 127.0.0.1 --port 8000
Docs/test UI: http://127.0.0.1:8000/docs      Health: http://127.0.0.1:8000/health

## Test everything
    python smoke_test.py                     (add a photo path to also test the image models)

## Endpoints
| Method | Path | Purpose |
|---|---|---|
| GET | /health | models, Ollama, Tesseract status |
| POST | /predict/{skin,chest,eye} | multipart `file` -> prediction, risk level, Grad-CAM heatmap (base64 PNG) |
| POST | /report/analyze | multipart `file` (+`gender`) -> lab values + rule-based status |
| POST | /report/explain | JSON `{findings}` -> streamed Qwen explanation (NDJSON) |
| POST | /risk/diabetes, /risk/heart | JSON inputs (all optional) -> probability, level, factors |
| POST | /assistant/chat | JSON `{messages, profile}` -> streamed NDJSON events |
| POST | /doctor/summary | JSON patient record -> streamed summary |

Streaming format: one JSON per line. Event types: `token`, `emergency`, `sources`, `error`, `done`.
An `emergency` event means the red-flag check fired and the LLM was skipped; show the SOS card.

## Notes
- Thresholds for skin/chest/eye/risk levels are provisional: edit `THRESHOLDS` in config.py.
- Heart model: in the training CSV target==1 means NO disease, so risk = 1 - P(target==1).
  If smoke_test shows the HIGH-risk profile scoring lower than the LOW-risk one, set
  `HEART_TARGET_1_MEANS_DISEASE = True` in config.py.
- Use a NON-thinking model: `ollama pull qwen3:4b-instruct-2507-q4_K_M` (the plain `qwen3:4b` writes out its reasoning).
- If it is too slow or memory is tight, set LLM_MODEL=qwen2.5:1.5b in .env.
