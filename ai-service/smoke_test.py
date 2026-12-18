"""Run AFTER starting the service:  python smoke_test.py
Checks every endpoint. Put a test image path in IMG to try the vision models."""
import io, json, sys, httpx
from PIL import Image, ImageDraw, ImageFont

BASE = "http://127.0.0.1:8000"
HEAD = {}          # add {"X-API-Key": "..."} if you set AI_API_KEY
IMG = sys.argv[1] if len(sys.argv) > 1 else None

def show(title, r):
    print(f"\n=== {title} -> {r.status_code}")
    try:
        d = r.json()
        d.pop("heatmap_png_base64", None); d.pop("ocr_text_preview", None)
        print(json.dumps(d, indent=1)[:1200])
    except Exception:
        print(r.text[:500])

def stream(title, path, body):
    print(f"\n=== {title}")
    with httpx.stream("POST", BASE + path, json=body, headers=HEAD, timeout=300) as r:
        for line in r.iter_lines():
            if not line: continue
            ev = json.loads(line)
            if ev["type"] == "token": print(ev["text"], end="", flush=True)
            else: print("\n[" + ev["type"] + "]", {k: v for k, v in ev.items() if k != "type"})

c = httpx.Client(timeout=120, headers=HEAD)
show("health", c.get(BASE + "/health"))

# risk sanity checks (heart: the high-risk profile should score clearly higher than the low-risk one)
show("diabetes (higher risk profile)", c.post(BASE + "/risk/diabetes", json={"Pregnancies": 6, "Glucose": 168, "BloodPressure": 74, "BMI": 36.5, "DiabetesPedigreeFunction": 0.6, "Age": 52}))
show("heart HIGH-risk profile", c.post(BASE + "/risk/heart", json={"age": 62, "sex": 1, "cp": 0, "trestbps": 150, "chol": 270, "fbs": 1, "restecg": 1, "thalach": 105, "exang": 1, "oldpeak": 3.2, "slope": 1, "ca": 3, "thal": 3}))
show("heart LOW-risk profile", c.post(BASE + "/risk/heart", json={"age": 35, "sex": 0, "cp": 2, "trestbps": 118, "chol": 190, "fbs": 0, "restecg": 0, "thalach": 180, "exang": 0, "oldpeak": 0.0, "slope": 2, "ca": 0, "thal": 2}))

# report analyzer with a synthetic image
img = Image.new("RGB", (1000, 380), "white"); d = ImageDraw.Draw(img)
try: font = ImageFont.truetype("arial.ttf", 30)
except Exception: font = ImageFont.load_default()
for i, line in enumerate(["COMPLETE BLOOD COUNT", "Hemoglobin  9.5  g/dL  12.0 - 15.5", "WBC  7.8  x10^3/uL  4.0 - 11.0", "Platelets  250  x10^3/uL  150 - 450", "Fasting Blood Sugar  132  mg/dL  70 - 99"]):
    d.text((30, 20 + i * 65), line, fill="black", font=font)
buf = io.BytesIO(); img.save(buf, "PNG")
r = c.post(BASE + "/report/analyze", files={"file": ("r.png", buf.getvalue(), "image/png")}, data={"gender": "female"})
show("report analyze", r)
if r.status_code == 200 and r.json()["findings"]:
    stream("report explain (Qwen)", "/report/explain", {"findings": r.json()["findings"]})

# assistant: red flag must NOT reach the LLM
stream("assistant RED FLAG", "/assistant/chat", {"messages": [{"role": "user", "content": "I have severe chest pain and sweating"}]})
stream("assistant normal", "/assistant/chat", {"messages": [{"role": "user", "content": "I have fever and a skin rash since 2 days"}], "profile": {"age": 28, "gender": "female", "allergies": ["penicillin"]}})

if IMG:
    for task in ("skin", "chest", "eye"):
        with open(IMG, "rb") as f:
            show(f"predict/{task}", c.post(BASE + f"/predict/{task}", files={"file": ("x.jpg", f.read(), "image/jpeg")}))
