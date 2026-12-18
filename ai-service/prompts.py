"""Prompt builders that need no heavy imports, so they can be unit-tested anywhere."""

CONSULT_SYSTEM = """You help a doctor write a consultation note from a chat between the doctor and the patient.
Use ONLY what was said in the conversation. Never invent symptoms, findings, diagnoses or medicines.
If something is unclear or missing, write "not stated".
Write short plain sections with these headings: Presenting complaint, Relevant history, Advice given by the doctor, Follow-up.
Keep it under 180 words. This is a draft for the doctor to review and edit."""

MAX_LINE = 600
MAX_TOTAL = 6000


def _profile(p):
    p = p or {}
    bits = []
    if p.get("age") is not None:
        bits.append(f"age {p['age']}")
    if p.get("gender"):
        bits.append(str(p["gender"]))
    if p.get("allergies"):
        bits.append("allergies: " + ", ".join(map(str, p["allergies"])))
    if p.get("conditions"):
        bits.append("known conditions: " + ", ".join(map(str, p["conditions"])))
    return "; ".join(bits)


def consultation_messages(data):
    """Chat messages for the LLM. Keeps the most recent part of a very long conversation."""
    lines = []
    for m in (data.get("transcript") or []):
        who = "Doctor" if m.get("from") == "doctor" else "Patient"
        text = str(m.get("text", "")).strip().replace("\n", " ")[:MAX_LINE]
        if text:
            lines.append(f"{who}: {text}")
    kept, total = [], 0
    for line in reversed(lines):
        if total + len(line) > MAX_TOTAL:
            break
        kept.append(line)
        total += len(line)
    kept.reverse()
    head = []
    if data.get("reason"):
        head.append(f"Reason given when booking: {str(data['reason'])[:300]}")
    prof = _profile(data.get("patient"))
    if prof:
        head.append(f"Patient: {prof}")
    user = "\n".join(head + ["Conversation:"] + kept)
    return [{"role": "system", "content": CONSULT_SYSTEM}, {"role": "user", "content": user}]
