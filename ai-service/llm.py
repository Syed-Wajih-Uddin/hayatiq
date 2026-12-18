import httpx, ollama
from config import OLLAMA_HOST, LLM_MODEL, LLM_CTX, LLM_MAX_TOKENS

client = ollama.Client(host=OLLAMA_HOST, timeout=300)


def available():
    try:
        r = httpx.get(f"{OLLAMA_HOST}/api/tags", timeout=2)
        names = [m["name"] for m in r.json().get("models", [])]
        return {"ollama": True, "models": names, "llm_ready": any(n.startswith(LLM_MODEL.split(":")[0]) and LLM_MODEL in n for n in names)}
    except Exception:
        return {"ollama": False, "models": [], "llm_ready": False}


def stream_chat(messages, max_tokens=LLM_MAX_TOKENS, temperature=0.3):
    kwargs = dict(model=LLM_MODEL, messages=messages, stream=True, keep_alive="30m",
                  options={"temperature": temperature, "num_ctx": LLM_CTX, "num_predict": max_tokens, "top_p": 0.9})
    try:
        it = client.chat(think=False, **kwargs)       # Qwen3: switch off slow "thinking" mode
    except TypeError:
        it = client.chat(**kwargs)
    for part in it:
        piece = part.message.content
        if piece:
            yield piece
