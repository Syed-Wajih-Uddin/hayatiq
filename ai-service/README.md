# HayatIQ AI Service (FastAPI)

Serves the image models, lab report reader, risk models and the RAG health assistant to the HayatIQ backend.

## Setup (Anaconda Prompt)

```
conda create -n hayatiq python=3.11 -y
conda activate hayatiq
cd ai-service
```

Install PyTorch first (CPU version shown; see pytorch.org for a GPU build):
```
pip install torch torchvision --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements.txt
copy .env.example .env
```

The trained models are already included in `models/skin`, `models/chest`, `models/eye` and `models/risk`.

You also need:
- **Tesseract OCR** installed and on PATH (for the lab report reader)
- **Ollama** installed and running (for the assistant)

## Build the assistant's knowledge base (once)

```
ollama pull qwen3:4b-instruct-2507-q4_K_M
ollama pull nomic-embed-text
python ingest_kb.py
```
Add more `.md` or `.txt` files to `knowledge/` and run it again to extend it.

## Run

```
uvicorn main:app --host 127.0.0.1 --port 8000
```
- Docs and test UI: http://127.0.0.1:8000/docs
- Health check: http://127.0.0.1:8000/health

## Test everything

```
python smoke_test.py
```
Add a photo path to also test the image models.

## Endpoints

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | Models, Ollama and Tesseract status |
| POST | `/predict/{skin,chest,eye}` | Image file to prediction, risk level and Grad-CAM heatmap (base64 PNG) |
| POST | `/report/analyze` | Report file (+ gender) to lab values with rule-based status |
| POST | `/report/explain` | JSON `{findings}` to a streamed Qwen explanation (NDJSON) |
| POST | `/risk/diabetes`, `/risk/heart` | JSON inputs (all optional) to probability, level and factors |
| POST | `/assistant/chat` | JSON `{messages, profile}` to streamed NDJSON events |
| POST | `/doctor/summary` | JSON patient record to a streamed summary |

**Streaming format:** one JSON object per line. Event types: `token`, `emergency`, `sources`, `error`, `done`. An `emergency` event means the red-flag check fired and the language model was skipped; the app shows the SOS card.

## Notes

- Thresholds for the skin, chest, eye and risk levels are provisional. Edit `THRESHOLDS` in `config.py`.
- Heart model: in the training CSV, `target == 1` means **no** disease, so risk = 1 − P(target == 1). If `smoke_test.py` shows the high-risk profile scoring lower than the low-risk one, set `HEART_TARGET_1_MEANS_DISEASE = True` in `config.py`.
- Use a non-thinking model (`qwen3:4b-instruct-2507-q4_K_M`). The plain `qwen3:4b` writes out its reasoning.
- If it is too slow or memory is tight, set `LLM_MODEL=qwen2.5:1.5b` in `.env`.
- Run the service on `127.0.0.1` only. The backend is the only program that should call it.
