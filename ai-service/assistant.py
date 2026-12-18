import json
import triage, rag, llm
from config import DISCLAIMER
from report import findings_to_prompt
from prompts import consultation_messages

SYSTEM = """You are HayatIQ's health information assistant for patients in Pakistan.
Rules:
- You are NOT a doctor. Never give a diagnosis or prescribe. Say what something "may" or "can" be associated with.
- Do not give medicine doses. For medicines, advise asking a doctor or pharmacist.
- When the user describes symptoms, ask at most two short follow-up questions (duration, severity, other symptoms) and give simple general care advice.
- Mention warning signs that mean they should see a doctor soon or go to emergency care.
- Use the patient profile (age, allergies, conditions) when relevant, e.g. avoid suggesting things they are allergic to.
- Use the reference notes if they are relevant; do not mention that you were given notes.
- Keep replies under 150 words, in simple language. Reply in English unless the user clearly writes in another language, then use that language.
- Give the answer directly. Do not explain your reasoning or restate these rules.
- Never say you are certain. Encourage seeing a healthcare professional for anything persistent or worrying."""


def _profile_line(p):
    if not p: return ""
    bits = []
    for k, label in (("age", "age"), ("gender", "gender"), ("bloodGroup", "blood group")):
        if p.get(k): bits.append(f"{label} {p[k]}")
    if p.get("allergies"): bits.append("allergies: " + ", ".join(p["allergies"]) if isinstance(p["allergies"], list) else f"allergies: {p['allergies']}")
    if p.get("conditions"): bits.append("known conditions: " + ", ".join(p["conditions"]) if isinstance(p["conditions"], list) else f"known conditions: {p['conditions']}")
    return "Patient profile: " + "; ".join(bits) + "." if bits else ""


def chat_stream(messages, profile=None):
    msgs = [{"role": m["role"], "content": m["content"][:2000]} for m in messages][-8:]
    last = next((m["content"] for m in reversed(msgs) if m["role"] == "user"), "")
    tri = triage.check(last)
    if tri:
        yield tri
        yield {"type": "done", "disclaimer": DISCLAIMER}
        return

    query = " ".join(m["content"] for m in msgs if m["role"] == "user")[-400:]
    notes = rag.retrieve(query)
    system = SYSTEM
    if _profile_line(profile): system += "\n" + _profile_line(profile)
    if notes:
        system += "\n\nReference notes:\n" + "\n---\n".join(n["text"] for n in notes)
        yield {"type": "sources", "sources": sorted({n["source"] for n in notes})}
    try:
        for tok in llm.stream_chat([{"role": "system", "content": system}] + msgs):
            yield {"type": "token", "text": tok}
    except Exception as e:
        yield {"type": "error", "message": "The AI assistant is currently unavailable. Please try again shortly, or contact a healthcare professional.", "detail": str(e)[:200]}
    yield {"type": "done", "disclaimer": DISCLAIMER}


EXPLAIN_SYSTEM = """You explain medical lab results to a patient in simple words.
Use ONLY the findings provided. Never invent values or tests. Do not diagnose; say "can be associated with" or "may suggest".
Start with a one-sentence overview, then explain each abnormal result in one short line, then give 2-3 general lifestyle tips if relevant.
Finish by advising the patient to discuss the results with their doctor. Keep it under 170 words."""


def explain_stream(findings, profile=None):
    abnormal = [f for f in findings if f["status"] != "normal"]
    if not findings:
        yield {"type": "error", "message": "No findings to explain."}; yield {"type": "done"}; return
    user = "Lab findings:\n" + findings_to_prompt(findings)
    if not abnormal: user += "\nAll values are within range."
    if _profile_line(profile): user += "\n" + _profile_line(profile)
    try:
        for tok in llm.stream_chat([{"role": "system", "content": EXPLAIN_SYSTEM}, {"role": "user", "content": user}], max_tokens=300):
            yield {"type": "token", "text": tok}
    except Exception as e:
        yield {"type": "error", "message": "AI explanation unavailable. The rule-based notes above still apply.", "detail": str(e)[:200]}
    yield {"type": "done", "disclaimer": DISCLAIMER}


SUMMARY_SYSTEM = """You help doctors by summarising a patient's record. Use ONLY the data provided; do not diagnose or invent facts.
Write short sections with these headings: Patient, Background, Recent issue, Key findings, Points to review.
Be concise (under 200 words). Use plain clinical language."""


def summary_stream(data):
    user = json.dumps(data, ensure_ascii=False)[:6000]
    try:
        for tok in llm.stream_chat([{"role": "system", "content": SUMMARY_SYSTEM}, {"role": "user", "content": user}], max_tokens=380, temperature=0.2):
            yield {"type": "token", "text": tok}
    except Exception as e:
        yield {"type": "error", "message": "AI summary unavailable.", "detail": str(e)[:200]}
    yield {"type": "done", "disclaimer": DISCLAIMER}


def consultation_stream(data):
    try:
        for tok in llm.stream_chat(consultation_messages(data), max_tokens=330, temperature=0.2):
            yield {"type": "token", "text": tok}
    except Exception as e:
        yield {"type": "error", "message": "AI draft unavailable. You can write the note yourself.", "detail": str(e)[:200]}
    yield {"type": "done", "disclaimer": DISCLAIMER}
