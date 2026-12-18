"""Medical report analyzer: OCR -> parse lab values -> rule-based range check. The LLM only explains the result."""
import io, json, re
from PIL import Image, ImageOps
from config import RANGES_FILE, TESSERACT_CMD

RANGES = json.load(open(RANGES_FILE, encoding="utf-8"))
_COMPILED = {k: [re.compile(p, re.I) for p in v["names"]] for k, v in RANGES.items()}
NUM = re.compile(r"\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?")
RANGE_RX = re.compile(r"(\d+(?:\.\d+)?)\s*(?:-|–|—|to)\s*(\d+(?:\.\d+)?)")


def _num(s):
    return float(s.replace(",", ""))


# ---------------------------------------------------------------- OCR
def _ocr_image(img: Image.Image):
    import pytesseract, os
    if os.path.exists(TESSERACT_CMD):
        pytesseract.pytesseract.tesseract_cmd = TESSERACT_CMD
    img = ImageOps.exif_transpose(img).convert("L")
    if img.width < 1600:
        s = 1600 / img.width
        img = img.resize((int(img.width * s), int(img.height * s)), Image.LANCZOS)
    img = ImageOps.autocontrast(img)
    texts = [pytesseract.image_to_string(img, config=f"--psm {p}") for p in (6, 4)]
    return texts


def extract_texts(data: bytes):
    """Returns a list of candidate OCR texts (we keep the one that parses best)."""
    if data[:4] == b"%PDF":
        import pymupdf
        doc = pymupdf.open(stream=data, filetype="pdf")
        native = "\n".join(p.get_text() for p in list(doc)[:6])
        if len(native.strip()) >= 50:
            return [native]
        texts = []
        for page in list(doc)[:4]:
            pix = page.get_pixmap(dpi=200)
            img = Image.open(io.BytesIO(pix.tobytes("png")))
            texts.append(_ocr_image(img))
        return ["\n".join(t[i] for t in texts) for i in range(2)]
    return _ocr_image(Image.open(io.BytesIO(data)))


# ---------------------------------------------------------------- parsing
def _reference(spec, gender):
    if "range" in spec:
        return list(spec["range"]), "typical adult range"
    if gender in ("male", "female"):
        return list(spec[gender]), f"typical adult {gender} range"
    return [min(spec["male"][0], spec["female"][0]), max(spec["male"][1], spec["female"][1])], "typical adult range (sex not given)"


def _scale(spec, v):
    s = spec.get("scale_if_above")
    return v / s[1] if s and v >= s[0] else v


def parse_text(text, gender=None):
    gender = (gender or "").lower() or None
    findings, seen = [], set()
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        low = line.lower()
        for test, rxs in _COMPILED.items():
            if test in seen:
                continue
            m = next((r.search(line) for r in rxs if r.search(line)), None)
            if not m:
                continue
            rest = line[m.end():]
            nm = NUM.search(rest)
            if not nm:
                continue
            spec = RANGES[test]
            value = _num(nm.group())
            # unit conversions (mmol/L, umol/L)
            if "mmol" in low and "mmol_factor" in spec:
                value *= spec["mmol_factor"]
            if ("umol" in low or "µmol" in low) and "umol_factor" in spec:
                value /= spec["umol_factor"]          # umol/L -> mg/dL
            value = _scale(spec, value)
            ref, source = _reference(spec, gender)
            # prefer the range printed on the report when it is plausible
            rr = RANGE_RX.search(rest[nm.end():])
            if rr:
                lo, hi = _num(rr.group(1)), _num(rr.group(2))
                lo, hi = _scale(spec, lo), _scale(spec, hi)
                if lo < hi and 0.3 * ref[1] <= hi <= 3 * ref[1] and lo <= ref[1]:
                    ref, source = [lo, hi], "range printed on your report"
            status = "normal"
            if value < ref[0]:
                status = "low"
            elif value > ref[1]:
                status = "high"
            crit = spec.get("critical")
            urgent = bool(crit and (value < crit[0] or value > crit[1]))
            findings.append({
                "test": test, "value": round(value, 2), "unit": spec["unit"], "reference": ref, "reference_source": source,
                "status": status, "urgent": urgent,
                "note": spec["low_note"] if status == "low" else spec["high_note"] if status == "high" else "Within the usual range.",
            })
            seen.add(test)
    return findings


def analyze_report(data: bytes, gender=None):
    texts = extract_texts(data)
    best, best_text = [], ""
    for t in (texts if isinstance(texts, list) else [texts]):
        f = parse_text(t, gender)
        if len(f) > len(best):
            best, best_text = f, t
    abnormal = [f for f in best if f["status"] != "normal"]
    return {
        "findings": best,
        "summary": {"tests_found": len(best), "abnormal": len(abnormal), "urgent": any(f["urgent"] for f in best)},
        "ocr_text_preview": best_text[:600],
        "warnings": ([] if best else ["No known lab values were recognised. Try a clearer, well-lit photo or the original PDF."]) +
                    (["One or more values are in a range that may need urgent medical attention."] if any(f["urgent"] for f in best) else []),
    }


def findings_to_prompt(findings):
    lines = []
    for f in findings:
        lines.append(f"- {f['test']}: {f['value']} {f['unit']} (reference {f['reference'][0]}-{f['reference'][1]}) -> {f['status'].upper()}")
    return "\n".join(lines)
