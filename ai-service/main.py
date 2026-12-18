import io, json, time, secrets, threading
from typing import Literal, Optional
from contextlib import asynccontextmanager

from fastapi import FastAPI, UploadFile, File, Form, Header, HTTPException, Depends
from fastapi.responses import StreamingResponse
from pydantic import BaseModel
from PIL import Image

import config, vision, risk, report, assistant, llm
from config import LOG_DIR, MAX_UPLOAD_MB


def auth(x_api_key: str = Header(default="")):
    if config.API_KEY and not secrets.compare_digest(x_api_key, config.API_KEY):
        raise HTTPException(401, "Invalid API key")


@asynccontextmanager
async def lifespan(app):
    threading.Thread(target=lambda: print("Model status:", vision.loaded_status()), daemon=True).start()
    yield

app = FastAPI(title="HayatIQ AI Service", version="1.0", lifespan=lifespan, dependencies=[Depends(auth)])


def _log(entry):
    try:
        LOG_DIR.mkdir(exist_ok=True)
        entry["ts"] = time.strftime("%Y-%m-%dT%H:%M:%S")
        with open(LOG_DIR / "ai_log.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(entry) + "\n")
    except Exception:
        pass


def _read_upload(file: UploadFile) -> bytes:
    data = file.file.read()
    if len(data) > MAX_UPLOAD_MB * 1024 * 1024:
        raise HTTPException(413, f"File too large (max {MAX_UPLOAD_MB} MB)")
    if not data:
        raise HTTPException(400, "Empty file")
    return data


def _ndjson(gen):
    return StreamingResponse((json.dumps(x, ensure_ascii=False) + "\n" for x in gen), media_type="application/x-ndjson")


# ------------------------------------------------------------------ health
@app.get("/health")
def health():
    import os
    return {"status": "ok", "models": vision.loaded_status(), "llm": llm.available(), "llm_model": config.LLM_MODEL,
            "tesseract_found": os.path.exists(config.TESSERACT_CMD)}


# ------------------------------------------------------------------ image screening
@app.post("/predict/{task}")
def predict(task: Literal["skin", "chest", "eye"], file: UploadFile = File(...), heatmap: bool = Form(True)):
    data = _read_upload(file)
    try:
        img = Image.open(io.BytesIO(data)); img.load()
    except Exception:
        raise HTTPException(400, "Could not read the image. Upload a JPG or PNG.")
    res = vision.analyze(task, img, heatmap)
    _log({"task": task, "label": res["prediction"]["label"], "confidence": res["prediction"]["confidence"],
          "risk": res["risk_level"], "latency_ms": res["latency_ms"]})
    return res


# ------------------------------------------------------------------ reports
@app.post("/report/analyze")
def report_analyze(file: UploadFile = File(...), gender: Optional[str] = Form(None)):
    data = _read_upload(file)
    try:
        res = report.analyze_report(data, gender)
    except Exception as e:
        raise HTTPException(422, f"Could not read this report: {e}")
    _log({"task": "report", "tests_found": res["summary"]["tests_found"], "abnormal": res["summary"]["abnormal"]})
    return res


class ExplainReq(BaseModel):
    findings: list[dict]
    profile: Optional[dict] = None


@app.post("/report/explain")
def report_explain(req: ExplainReq):
    return _ndjson(assistant.explain_stream(req.findings, req.profile))


# ------------------------------------------------------------------ risk
class DiabetesIn(BaseModel):
    Pregnancies: Optional[float] = None
    Glucose: Optional[float] = None
    BloodPressure: Optional[float] = None
    SkinThickness: Optional[float] = None
    Insulin: Optional[float] = None
    BMI: Optional[float] = None
    DiabetesPedigreeFunction: Optional[float] = None
    Age: Optional[float] = None


class HeartIn(BaseModel):
    age: Optional[float] = None
    sex: Optional[int] = None         # 1 = male, 0 = female
    cp: Optional[int] = None          # chest pain type 0-3
    trestbps: Optional[float] = None  # resting BP
    chol: Optional[float] = None
    fbs: Optional[int] = None         # fasting sugar > 120: 1/0
    restecg: Optional[int] = None
    thalach: Optional[float] = None   # max heart rate
    exang: Optional[int] = None
    oldpeak: Optional[float] = None
    slope: Optional[int] = None
    ca: Optional[int] = None
    thal: Optional[int] = None


@app.post("/risk/diabetes")
def risk_diabetes(body: DiabetesIn):
    res = risk.predict("diabetes", body.model_dump())
    _log({"task": "risk_diabetes", "risk": res["risk_level"], "p": res["risk_probability"]})
    return res


@app.post("/risk/heart")
def risk_heart(body: HeartIn):
    res = risk.predict("heart", body.model_dump())
    _log({"task": "risk_heart", "risk": res["risk_level"], "p": res["risk_probability"]})
    return res


# ------------------------------------------------------------------ assistant / doctor
class Msg(BaseModel):
    role: Literal["user", "assistant"]
    content: str


class ChatReq(BaseModel):
    messages: list[Msg]
    profile: Optional[dict] = None


@app.post("/assistant/chat")
def assistant_chat(req: ChatReq):
    if not req.messages:
        raise HTTPException(400, "No messages")
    msgs = [m.model_dump() for m in req.messages]
    def gen():
        n = 0
        for ev in assistant.chat_stream(msgs, req.profile):
            if ev["type"] == "emergency":
                _log({"task": "assistant", "emergency": ev["category"]})
            n += ev["type"] == "token"
            yield ev
    return _ndjson(gen())


@app.post("/doctor/summary")
def doctor_summary(data: dict):
    return _ndjson(assistant.summary_stream(data))


@app.post("/consultation/summary")
def consultation_summary(data: dict):
    return _ndjson(assistant.consultation_stream(data))
