"""Image models: skin, chest, eye. EfficientNet (timm) + temperature scaling + Grad-CAM."""
import base64, io, json, threading, time, importlib.util, traceback
import numpy as np
import torch, timm
import torchvision.transforms as T
from PIL import Image, ImageOps

from config import MODELS_DIR, TORCH_THREADS, THRESHOLDS, DISCLAIMER

torch.set_num_threads(TORCH_THREADS)
_lock = threading.Lock()
_cache = {}

DISPLAY = {
    "chest": {"NORMAL": "No pneumonia pattern detected", "PNEUMONIA": "Possible pneumonia pattern"},
}


class VisionModel:
    def __init__(self, name):
        d = MODELS_DIR / name
        self.name = name
        self.meta = json.load(open(d / f"{name}_meta.json"))
        self.classes = self.meta["classes"]
        self.size = int(self.meta["img_size"])
        self.temp = float(self.meta.get("temperature", 1.0))
        self.mean, self.std = self.meta["mean"], self.meta["std"]
        net = timm.create_model(self.meta["arch"], pretrained=False, num_classes=len(self.classes))
        net.load_state_dict(torch.load(d / f"{name}_model.pt", map_location="cpu", weights_only=True))
        self.net = net.eval()
        self.tfm = T.Compose([T.Resize((self.size, self.size)), T.ToTensor(), T.Normalize(self.mean, self.std)])
        self.pre = None
        if name == "eye":
            spec = importlib.util.spec_from_file_location("eye_preprocess", d / "eye_preprocess.py")
            mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
            self.pre = mod.preprocess_fundus

    def names(self):
        return self.meta.get("display_names") or DISPLAY.get(self.name) or {c: c for c in self.classes}

    def _gradcam(self, x):
        try:
            from pytorch_grad_cam import GradCAM
            from pytorch_grad_cam.utils.image import show_cam_on_image
            with torch.enable_grad():
                with GradCAM(model=self.net, target_layers=[self.net.blocks[-1][-1]]) as cam:
                    g = cam(input_tensor=x, targets=None)[0]
            mean = np.array(self.mean).reshape(1, 1, 3); std = np.array(self.std).reshape(1, 1, 3)
            rgb = np.clip(x[0].permute(1, 2, 0).numpy() * std + mean, 0, 1).astype(np.float32)
            overlay = show_cam_on_image(rgb, g, use_rgb=True)
            im = Image.fromarray(overlay).resize((512, 512), Image.BICUBIC)
            buf = io.BytesIO(); im.save(buf, "PNG")
            return base64.b64encode(buf.getvalue()).decode()
        except Exception:
            traceback.print_exc()
            return None

    def predict(self, img, heatmap=True):
        if self.pre is not None:
            img = Image.fromarray(self.pre(np.array(img)))
        x = self.tfm(img).unsqueeze(0)
        with _lock:
            with torch.no_grad():
                logits = (self.net(x) + self.net(torch.flip(x, dims=[3]))) / 2   # flip-TTA, as in training eval
            probs = torch.softmax(logits / self.temp, 1)[0].numpy()
            cam = self._gradcam(x) if heatmap else None
        return probs, cam


def get_model(name):
    if name not in _cache:
        _cache[name] = VisionModel(name)
    return _cache[name]


def loaded_status():
    out = {}
    for n in ("skin", "chest", "eye"):
        try:
            get_model(n); out[n] = "ok"
        except Exception as e:
            out[n] = f"error: {e}"
    return out


# ---------------------------------------------------------------- interpretation
def _level(v, med, high):
    return "high" if v >= high else "medium" if v >= med else "low"


def _interpret_skin(p):
    concern = p.get("mel", 0) + p.get("bcc", 0) + p.get("akiec", 0)
    level = _level(concern, THRESHOLDS["skin_medium"], THRESHOLDS["skin_high"])
    rec = {
        "high": "This image has features resembling lesions that need prompt specialist assessment. Please see a dermatologist soon rather than waiting to see if it changes.",
        "medium": "The result is uncertain. A dermatology check-up is recommended. Watch for Asymmetry, irregular Borders, multiple Colours, Diameter over 6 mm and Evolution (changes).",
        "low": "The image looks more like a common benign lesion, but this tool can miss skin cancers. See a doctor if it changes, bleeds, itches or worries you.",
    }[level]
    return level, {"name": "skin_cancer_concern_probability", "value": round(float(concern), 4)}, rec


def _interpret_chest(p):
    v = p.get("PNEUMONIA", 0)
    level = _level(v, THRESHOLDS["chest_medium"], THRESHOLDS["chest_high"])
    rec = {
        "high": "The X-ray shows a pattern that may indicate pneumonia. Please see a doctor today, especially if you have fever, cough or breathing difficulty.",
        "medium": "The result is borderline. A clinical examination and radiologist review are recommended.",
        "low": "No clear pneumonia pattern was detected, but this does not rule out lung disease. See a doctor if symptoms continue.",
    }[level]
    return level, {"name": "pneumonia_pattern_probability", "value": round(float(v), 4)}, rec


def _interpret_eye(p, classes):
    ref = sum(p[c] for c in classes[2:])
    severe = sum(p[c] for c in classes[3:])
    level = "high" if (ref >= THRESHOLDS["eye_high"] or severe >= 0.30) else "medium" if ref >= THRESHOLDS["eye_medium"] else "low"
    rec = {
        "high": "Signs consistent with moderate or more advanced diabetic retinopathy were detected. Please see an eye specialist (ophthalmologist) soon, and urgently if your vision changes suddenly.",
        "medium": "Some signs of diabetic retinopathy are possible. An eye examination is recommended.",
        "low": "No referable diabetic retinopathy was detected. If you have diabetes, keep having a yearly eye exam.",
    }[level]
    return level, {"name": "referable_retinopathy_probability", "value": round(float(ref), 4)}, rec


def _image_warnings(task, img, top_conf):
    w = []
    a = np.asarray(img.resize((64, 64))).astype(np.float32)
    if task == "chest":
        colorfulness = float(np.abs(a[..., 0] - a[..., 1]).mean() + np.abs(a[..., 1] - a[..., 2]).mean())
        if colorfulness > 15:
            w.append("This does not look like a standard greyscale chest X-ray; results may be unreliable.")
    if a.mean() < 20:
        w.append("The image is very dark. Retake it in better lighting.")
    if min(img.size) < 120:
        w.append("The image resolution is very low; results may be unreliable.")
    if top_conf < THRESHOLDS["low_confidence"]:
        w.append("The model is not confident about this image. Treat the result as uncertain.")
    return w


def analyze(task, img: Image.Image, heatmap=True):
    t0 = time.time()
    img = ImageOps.exif_transpose(img).convert("RGB")
    m = get_model(task)
    probs, cam = m.predict(img, heatmap)
    p = {c: float(v) for c, v in zip(m.classes, probs)}
    names = m.names()
    top = max(p, key=p.get)

    if task == "skin":
        level, metric, rec = _interpret_skin(p)
    elif task == "chest":
        level, metric, rec = _interpret_chest(p)
    else:
        level, metric, rec = _interpret_eye(p, m.classes)

    tm = m.meta.get("metrics", {})
    return {
        "task": task,
        "prediction": {"label": top, "name": names.get(top, top), "confidence": round(p[top], 4)},
        "probabilities": [{"label": c, "name": names.get(c, c), "probability": round(v, 4)}
                          for c, v in sorted(p.items(), key=lambda t: -t[1])],
        "risk_level": level,
        "key_metric": metric,
        "recommendation": rec,
        "warnings": _image_warnings(task, img, p[top]),
        "heatmap_png_base64": cam,
        "model": {"arch": m.meta["arch"], "dataset": m.meta.get("dataset"), "task": m.meta.get("task"),
                  "note": m.meta.get("note"),
                  "test_metrics": {k: round(tm[k], 3) for k in ("accuracy", "balanced_accuracy", "auc_macro_ovr", "qwk") if k in tm}},
        "disclaimer": DISCLAIMER,
        "latency_ms": int((time.time() - t0) * 1000),
    }
