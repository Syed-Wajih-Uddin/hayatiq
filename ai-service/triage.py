"""Rule-based red-flag triage. Runs BEFORE the LLM; emergencies never wait for a model."""
import re
from config import EMERGENCY_NUMBERS

_NEG = re.compile(r"\b(no|not|without|never|denies|don'?t have|doesn'?t have)\s+(?:\w+\s+)?$", re.I)

# (category, regex, title, message, check_negation)
RULES = [
    ("suicide_selfharm", r"suicid|kill(?:ing)? myself|end(?:ing)? (?:my life|it all)|take my own life|(?:want|wanna) to die|better off dead|don'?t want to (?:live|be alive)|no reason to live|self[- ]?harm|(?:hurt|hurting|cut|cutting) myself|khud ?kushi",
     "You are not alone",
     "I'm really sorry you are feeling this way. Your safety matters most right now. Please contact someone you trust immediately and stay with them, "
     "or call emergency services (1122) / go to the nearest emergency room if you may act on these thoughts. A mental-health professional can help, and you do not have to face this alone.", False),
    ("heart_attack", r"chest (?:pain|pressure|tightness|heaviness)|(?:pain|pressure|tightness|heaviness|squeezing) in (?:my |the )?chest|heart attack|seene m(?:e|ein) dard|pain spreading to (?:my )?(?:left )?arm",
     "Possible heart emergency",
     "Chest pain can be a sign of a heart attack. Stop what you are doing, sit down, and call emergency services now. Do not drive yourself. If you are not allergic and a doctor has not told you otherwise, chewing one regular aspirin can help while you wait.", True),
    ("breathing", r"(?:can'?t|cannot|unable to|struggling to|hard to|difficulty) breath|trouble breathing|short(?:ness)? of breath|gasping|saans nahi|saans lene m",
     "Breathing difficulty",
     "Severe or sudden difficulty breathing is an emergency. Sit upright, loosen tight clothing and call emergency services now, especially if lips look blue, you cannot speak a full sentence, or you have chest pain.", True),
    ("stroke", r"face (?:is )?droop|slurred speech|sudden(?:ly)? (?:weak|numb)|sudden (?:loss of vision|confusion)|can'?t (?:move|lift) (?:my )?(?:arm|leg)|one side of (?:my |the )?(?:body|face)|worst headache",
     "Possible stroke",
     "These can be signs of a stroke, where every minute counts. Call emergency services now and note the time symptoms started. Do not give food or drink.", True),
    ("pregnancy", r"pregnan\w*.{0,40}(?:heavy bleeding|severe (?:abdominal )?pain|no movement)",
     "Pregnancy emergency",
     "Heavy bleeding, severe abdominal pain or reduced baby movements in pregnancy need urgent care. Go to the nearest hospital with an obstetric emergency service now.", True),
    ("bleeding", r"(?:heavy|severe|uncontrolled|profuse) bleeding|bleeding (?:won'?t|will not|does not) stop|vomiting blood|coughing (?:up )?blood|blood in (?:my )?vomit",
     "Serious bleeding",
     "Press firmly on the wound with a clean cloth and keep pressure on it. Call emergency services now. For vomiting or coughing blood go to the nearest emergency room immediately.", True),
    ("unconscious_seizure", r"unconscious|passed out|unresponsive|not responding|seizure|convulsion|\bfits\b|behosh|fainted and",
     "Loss of consciousness or seizure",
     "Call emergency services now. Lay the person on their side, keep the airway clear, do not put anything in their mouth and do not restrain them. Time the seizure.", True),
    ("anaphylaxis", r"anaphyla|(?:throat|tongue|lips|face) (?:is |are )?(?:swell|swollen|closing)|swelling (?:of|in) (?:the |my )?(?:throat|tongue|face)",
     "Severe allergic reaction",
     "Swelling of the face or throat can be life-threatening. Call emergency services now. If you carry an epinephrine auto-injector, use it immediately.", True),
    ("poisoning", r"overdose|swallowed (?:poison|pesticide|bleach|kerosene|acid)|poison(?:ed|ing)|took too many (?:pills|tablets)",
     "Possible poisoning or overdose",
     "Call emergency services or go to the nearest emergency room now. Do not induce vomiting. Bring the container or tablets with you.", True),
    ("snakebite", r"snake ?bite|bitten by (?:a )?snake|saanp (?:ne )?k(?:aat|at)",
     "Snake bite",
     "Go to the nearest hospital immediately. Keep the person calm and the bitten limb still and below heart level. Do not cut the wound, suck the venom or apply a tight tourniquet.", True),
    ("infant_emergency", r"(?:baby|infant|newborn)\b.{0,40}(?:not breathing|turning blue|blue lips|limp|unresponsive)",
     "Infant emergency",
     "Call emergency services now. If the baby is not breathing, start infant CPR if you know how and the dispatcher can guide you.", True),
]
_COMPILED = [(c, re.compile(rx, re.I), t, m, neg) for c, rx, t, m, neg in RULES]


def check(text: str):
    t = text.lower()
    for cat, rx, title, msg, neg in _COMPILED:
        for m in rx.finditer(t):
            if neg and _NEG.search(t[max(0, m.start() - 25):m.start()]):
                continue
            return {"type": "emergency", "category": cat, "title": title, "message": msg,
                    "numbers": EMERGENCY_NUMBERS, "actions": ["call_emergency", "open_sos"]}
    return None
