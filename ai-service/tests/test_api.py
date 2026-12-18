"""API tests for the running service. They need the trained models, so they are skipped
automatically on machines that do not have torch / the models folder."""
import base64
import io
import json
from pathlib import Path

import pytest

pytest.importorskip("torch")
pytest.importorskip("timm")
pytest.importorskip("fastapi")
from fastapi.testclient import TestClient  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

MODELS = Path(__file__).resolve().parents[1] / "models"
pytestmark = pytest.mark.skipif(not (MODELS / "skin" / "skin_model.pt").exists(), reason="trained models not found in models/")


@pytest.fixture(scope="module")
def client():
    import main
    with TestClient(main.app) as c:
        yield c


def image_bytes(size=(320, 320), mode="RGB", fmt="JPEG"):
    import random
    rnd = random.Random(1)
    img = Image.new(mode, size)
    px = img.load()
    for x in range(size[0]):
        for y in range(size[1]):
            v = rnd.randint(0, 255)
            px[x, y] = (v, v // 2, 255 - v) if mode == "RGB" else v
    buf = io.BytesIO()
    img.save(buf, fmt)
    return buf.getvalue()


def events(resp):
    return [json.loads(l) for l in resp.text.splitlines() if l.strip()]


# ---------------------------------------------------------------- health
def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    body = r.json()
    assert body["models"] == {"skin": "ok", "chest": "ok", "eye": "ok"}


# ---------------------------------------------------------------- image models
@pytest.mark.parametrize("task,classes", [("skin", 7), ("chest", 2), ("eye", 5)])
def test_predict_returns_a_complete_result(client, task, classes):
    r = client.post(f"/predict/{task}", files={"file": ("x.jpg", image_bytes(), "image/jpeg")})
    assert r.status_code == 200, r.text
    b = r.json()
    assert b["task"] == task
    probs = b["probabilities"]
    assert len(probs) == classes
    assert abs(sum(p["probability"] for p in probs) - 1) < 0.02, "probabilities sum to 1"
    assert probs == sorted(probs, key=lambda p: -p["probability"])
    assert b["prediction"]["label"] == probs[0]["label"]
    assert b["risk_level"] in {"low", "medium", "high"}
    assert 0 <= b["key_metric"]["value"] <= 1
    assert b["recommendation"] and b["disclaimer"]
    png = base64.b64decode(b["heatmap_png_base64"])
    assert png[:8] == b"\x89PNG\r\n\x1a\n", "Grad-CAM heatmap is a real PNG"
    assert b["model"]["test_metrics"]


def test_heatmap_can_be_switched_off(client):
    r = client.post("/predict/skin", files={"file": ("x.jpg", image_bytes(), "image/jpeg")}, data={"heatmap": "false"})
    assert r.status_code == 200 and r.json()["heatmap_png_base64"] is None


def test_png_and_grayscale_inputs_work(client):
    assert client.post("/predict/chest", files={"file": ("x.png", image_bytes(mode="L", fmt="PNG"), "image/png")}).status_code == 200
    assert client.post("/predict/skin", files={"file": ("x.png", image_bytes(fmt="PNG"), "image/png")}).status_code == 200


def test_chest_warns_about_colour_photos(client):
    r = client.post("/predict/chest", files={"file": ("x.jpg", image_bytes(), "image/jpeg")}).json()
    assert any("greyscale" in w for w in r["warnings"])


def test_predictions_are_deterministic(client):
    img = image_bytes()
    a = client.post("/predict/skin", files={"file": ("x.jpg", img, "image/jpeg")}, data={"heatmap": "false"}).json()
    b = client.post("/predict/skin", files={"file": ("x.jpg", img, "image/jpeg")}, data={"heatmap": "false"}).json()
    assert a["probabilities"] == b["probabilities"]


def test_bad_uploads(client):
    assert client.post("/predict/skin", files={"file": ("x.jpg", b"not an image", "image/jpeg")}).status_code == 400
    assert client.post("/predict/skin", files={"file": ("x.jpg", b"", "image/jpeg")}).status_code == 400
    assert client.post("/predict/liver", files={"file": ("x.jpg", image_bytes(), "image/jpeg")}).status_code == 422
    assert client.post("/predict/skin", files={"file": ("x.jpg", b"\xff\xd8\xff" + b"0" * (11 * 1024 * 1024), "image/jpeg")}).status_code == 413


# ---------------------------------------------------------------- risk models
HEART_HIGH = dict(age=62, sex=1, cp=0, trestbps=150, chol=270, fbs=1, restecg=1, thalach=105, exang=1, oldpeak=3.2, slope=1, ca=3, thal=3)
HEART_LOW = dict(age=35, sex=0, cp=2, trestbps=118, chol=190, fbs=0, restecg=0, thalach=180, exang=0, oldpeak=0.0, slope=2, ca=0, thal=2)


def test_heart_risk_direction_is_correct(client):
    hi = client.post("/risk/heart", json=HEART_HIGH).json()
    lo = client.post("/risk/heart", json=HEART_LOW).json()
    assert hi["risk_probability"] > 0.6 > 0.3 > lo["risk_probability"]
    assert hi["risk_level"] == "high" and lo["risk_level"] == "low"
    assert hi["flags"] and not lo["flags"]


def test_diabetes_risk_direction_is_correct(client):
    hi = client.post("/risk/diabetes", json=dict(Pregnancies=6, Glucose=168, BloodPressure=74, BMI=36.5, DiabetesPedigreeFunction=0.6, Age=52)).json()
    lo = client.post("/risk/diabetes", json=dict(Pregnancies=0, Glucose=85, BloodPressure=66, BMI=22, DiabetesPedigreeFunction=0.2, Age=24)).json()
    assert hi["risk_probability"] > lo["risk_probability"] + 0.3
    assert hi["risk_level"] in {"moderate", "high"} and lo["risk_level"] == "low"


def test_risk_models_cope_with_missing_inputs(client):
    r = client.post("/risk/diabetes", json={"Glucose": 140, "Age": 45}).json()
    assert r["inputs_provided"] == 2 and "BMI" in r["missing_inputs_filled_with_typical_values"]
    assert 0 <= r["risk_probability"] <= 1
    assert client.post("/risk/heart", json={}).status_code == 200
    assert client.post("/risk/diabetes", json={"Glucose": 0}).json()["inputs_provided"] == 0, "0 glucose means 'not measured'"
    assert client.post("/risk/heart", json={"age": "old"}).status_code == 422


# ---------------------------------------------------------------- lab report OCR
def test_report_ocr_end_to_end(client):
    pytest.importorskip("pytesseract")
    import config
    if not Path(config.TESSERACT_CMD).exists():
        pytest.skip("Tesseract is not installed")
    from PIL import ImageFont
    try:
        font = ImageFont.truetype("arial.ttf", 30)
    except OSError:
        font = ImageFont.load_default(size=30)      # Pillow >= 10.1; tiny default text cannot be read by OCR
    img = Image.new("RGB", (1000, 380), "white")
    d = ImageDraw.Draw(img)
    for i, line in enumerate(["COMPLETE BLOOD COUNT", "Hemoglobin  9.5  g/dL  12.0 - 15.5", "WBC  7.8  x10^3/uL  4.0 - 11.0", "Platelets  250  x10^3/uL  150 - 450", "Fasting Blood Sugar  132  mg/dL  70 - 99"]):
        d.text((30, 20 + i * 65), line, fill="black", font=font)
    buf = io.BytesIO(); img.save(buf, "PNG")
    r = client.post("/report/analyze", files={"file": ("r.png", buf.getvalue(), "image/png")}, data={"gender": "female"})
    assert r.status_code == 200, r.text
    f = {x["test"]: x for x in r.json()["findings"]}
    assert f["Hemoglobin"]["status"] == "low"
    assert f["Glucose"]["status"] == "high"
    assert f["WBC"]["status"] == "normal"


def test_report_with_no_lab_values_warns(client):
    pytest.importorskip("pytesseract")
    import config
    if not Path(config.TESSERACT_CMD).exists():
        pytest.skip("Tesseract is not installed")
    from PIL import ImageFont
    img = Image.new("RGB", (800, 200), "white")
    ImageDraw.Draw(img).text((20, 20), "Hello this is not a lab report", fill="black", font=ImageFont.load_default(size=30) if hasattr(ImageFont, "load_default") else None)
    buf = io.BytesIO(); img.save(buf, "PNG")
    r = client.post("/report/analyze", files={"file": ("r.png", buf.getvalue(), "image/png")})
    assert r.status_code == 200 and r.json()["findings"] == [] and r.json()["warnings"]


# ---------------------------------------------------------------- assistant (LLM replaced by a stub)
@pytest.fixture
def fake_llm(monkeypatch):
    import llm, rag
    monkeypatch.setattr(rag, "retrieve", lambda q, k=3: [{"text": "Fever note", "source": "fever.md", "similarity": 0.9}])
    seen = {}

    def stream(messages, **kw):
        seen["messages"] = messages
        yield "Rest "
        yield "and drink fluids."
    monkeypatch.setattr(llm, "stream_chat", stream)
    return seen


def test_chat_streams_tokens_and_uses_profile_and_notes(client, fake_llm):
    r = client.post("/assistant/chat", json={"messages": [{"role": "user", "content": "I have a fever"}], "profile": {"age": 30, "allergies": ["Penicillin"], "conditions": ["Asthma"]}})
    ev = events(r)
    assert "".join(e["text"] for e in ev if e["type"] == "token") == "Rest and drink fluids."
    assert ev[-1]["type"] == "done" and ev[-1]["disclaimer"]
    assert {"type": "sources", "sources": ["fever.md"]} in ev
    system = fake_llm["messages"][0]["content"]
    assert "Penicillin" in system and "Asthma" in system and "Fever note" in system
    assert "Do not give medicine doses" in system


def test_red_flag_never_reaches_the_llm(client, monkeypatch):
    import llm
    def boom(*a, **k):
        raise AssertionError("LLM must not be called for an emergency")
    monkeypatch.setattr(llm, "stream_chat", boom)
    ev = events(client.post("/assistant/chat", json={"messages": [{"role": "user", "content": "severe chest pain"}]}))
    assert ev[0]["type"] == "emergency" and ev[0]["category"] == "heart_attack"
    assert ev[-1]["type"] == "done"
    assert not any(e["type"] == "token" for e in ev)


def test_llm_failure_is_reported_not_crashed(client, monkeypatch):
    import llm, rag
    monkeypatch.setattr(rag, "retrieve", lambda q, k=3: [])
    def down(*a, **k):
        raise ConnectionError("ollama is not running")
        yield  # pragma: no cover
    monkeypatch.setattr(llm, "stream_chat", down)
    ev = events(client.post("/assistant/chat", json={"messages": [{"role": "user", "content": "hello"}]}))
    assert any(e["type"] == "error" for e in ev) and ev[-1]["type"] == "done"


def test_chat_validation(client):
    assert client.post("/assistant/chat", json={"messages": []}).status_code == 400
    assert client.post("/assistant/chat", json={"messages": [{"role": "system", "content": "x"}]}).status_code == 422


def test_only_the_last_eight_messages_are_sent(client, fake_llm):
    msgs = [{"role": "user" if i % 2 == 0 else "assistant", "content": f"m{i}"} for i in range(21)]
    client.post("/assistant/chat", json={"messages": msgs})
    sent = fake_llm["messages"]
    assert len(sent) == 1 + 8, "system prompt + 8 most recent messages"


def test_report_explanation_and_doctor_summary_stream(client, monkeypatch):
    import llm
    monkeypatch.setattr(llm, "stream_chat", lambda m, **k: iter(["A ", "B"]))
    f = [{"test": "Hemoglobin", "value": 9.5, "unit": "g/dL", "reference": [12, 15.5], "status": "low"}]
    ev = events(client.post("/report/explain", json={"findings": f}))
    assert "".join(e["text"] for e in ev if e["type"] == "token") == "A B"
    ev = events(client.post("/doctor/summary", json={"patient": {"age": 40}}))
    assert ev[-1]["type"] == "done"
    assert events(client.post("/report/explain", json={"findings": []}))[0]["type"] == "error"


def test_consultation_note_draft_streams_and_survives_llm_failure(client, monkeypatch):
    import llm
    seen = {}

    def ok(messages, **kw):
        seen["m"] = messages
        yield "Presenting complaint: fever."
    monkeypatch.setattr(llm, "stream_chat", ok)
    body = {"reason": "Fever", "patient": {"allergies": ["Latex"]}, "transcript": [{"from": "patient", "text": "I feel hot"}]}
    ev = events(client.post("/consultation/summary", json=body))
    assert "".join(e["text"] for e in ev if e["type"] == "token") == "Presenting complaint: fever."
    assert "Latex" in seen["m"][1]["content"] and "Patient: I feel hot" in seen["m"][1]["content"]
    assert ev[-1]["type"] == "done"

    def down(*a, **k):
        raise ConnectionError("ollama is not running")
        yield  # pragma: no cover
    monkeypatch.setattr(llm, "stream_chat", down)
    ev = events(client.post("/consultation/summary", json=body))
    assert any(e["type"] == "error" for e in ev) and ev[-1]["type"] == "done"


# ---------------------------------------------------------------- security
def test_api_key_is_enforced_when_configured(client, monkeypatch):
    import config
    monkeypatch.setattr(config, "API_KEY", "s3cret")
    assert client.get("/health").status_code == 401
    assert client.get("/health", headers={"X-API-Key": "wrong"}).status_code == 401
    assert client.get("/health", headers={"X-API-Key": "s3cret"}).status_code == 200
