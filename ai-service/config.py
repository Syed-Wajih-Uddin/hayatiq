import os
from pathlib import Path
from dotenv import load_dotenv

BASE = Path(__file__).resolve().parent
load_dotenv(BASE / ".env")

MODELS_DIR = BASE / "models"
LOG_DIR = BASE / "logs"
KB_DIR = BASE / "knowledge"
RAG_DIR = BASE / "rag_store"
RANGES_FILE = BASE / "reference_ranges.json"

OLLAMA_HOST = os.getenv("OLLAMA_HOST", "http://127.0.0.1:11434")
LLM_MODEL = os.getenv("LLM_MODEL", "qwen3:4b-instruct-2507-q4_K_M")   # non-thinking model; fallback: qwen2.5:1.5b
EMBED_MODEL = os.getenv("EMBED_MODEL", "nomic-embed-text")
TESSERACT_CMD = os.getenv("TESSERACT_CMD", r"C:\Program Files\Tesseract-OCR\tesseract.exe")
API_KEY = os.getenv("AI_API_KEY", "")                   # Node backend sends this in X-API-Key
TORCH_THREADS = int(os.getenv("TORCH_THREADS", "4"))    # leave CPU for Ollama
MAX_UPLOAD_MB = 10

# LLM generation limits (CPU-friendly)
LLM_CTX = 2048
LLM_MAX_TOKENS = 320
RAG_TOP_K = 3
RAG_MIN_SIM = float(os.getenv("RAG_MIN_SIM", "0.45"))

EMERGENCY_NUMBERS = [
    {"name": "Rescue 1122", "number": "1122"},
    {"name": "Edhi Ambulance", "number": "115"},
    {"name": "Chhipa Ambulance", "number": "1020"},
]

# PROVISIONAL thresholds - not yet tuned on validation data. Adjust here.
THRESHOLDS = {
    "skin_medium": 0.25, "skin_high": 0.50,     # P(melanoma)+P(bcc)+P(akiec)
    "chest_medium": 0.40, "chest_high": 0.70,   # P(pneumonia pattern)
    "eye_medium": 0.30, "eye_high": 0.60,       # P(grade >= 2)
    "diabetes_medium": 0.25, "diabetes_high": 0.50,
    "heart_medium": 0.33, "heart_high": 0.66,
    "low_confidence": 0.50,
}

# In the heart.csv used for training, target==1 means NO disease (prevalence 0.543 matches
# the Cleveland data where 54% are disease-free). So risk = 1 - P(target==1).
HEART_TARGET_1_MEANS_DISEASE = False

DISCLAIMER = ("HayatIQ provides AI-generated screening information, not a medical diagnosis. "
              "Always consult a qualified healthcare professional. In an emergency call 1122.")
