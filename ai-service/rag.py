"""Tiny RAG: ChromaDB + nomic-embed-text via Ollama. Vectors are L2-normalised so L2 distance ranks like cosine."""
import re
import numpy as np
import chromadb
import llm
from config import RAG_DIR, KB_DIR, EMBED_MODEL, RAG_TOP_K, RAG_MIN_SIM

_col = None


def _collection():
    global _col
    if _col is None:
        _col = chromadb.PersistentClient(path=str(RAG_DIR)).get_or_create_collection("health_kb")
    return _col


def _embed(texts, kind):
    prefix = "search_document: " if kind == "doc" else "search_query: "
    resp = llm.client.embed(model=EMBED_MODEL, input=[prefix + t for t in texts])
    v = np.array(resp.embeddings, dtype=np.float32)
    v /= (np.linalg.norm(v, axis=1, keepdims=True) + 1e-9)
    return v.tolist()


def _chunks(text, title, size=700):
    paras = [p.strip() for p in re.split(r"\n\s*\n", text) if p.strip()]
    buf, out = "", []
    for p in paras:
        if buf and len(buf) + len(p) > size:
            out.append(buf); buf = ""
        buf += ("\n" if buf else "") + p
    if buf: out.append(buf)
    return [f"{title}: {c}" for c in out]


def ingest():
    client = chromadb.PersistentClient(path=str(RAG_DIR))
    try: client.delete_collection("health_kb")
    except Exception: pass
    col = client.get_or_create_collection("health_kb")
    ids, docs, metas = [], [], []
    for f in sorted(list(KB_DIR.glob("*.md")) + list(KB_DIR.glob("*.txt"))):
        title = f.stem.replace("_", " ").title()
        for i, c in enumerate(_chunks(f.read_text(encoding="utf-8"), title)):
            ids.append(f"{f.stem}-{i}"); docs.append(c); metas.append({"source": f.name})
    for i in range(0, len(docs), 16):
        col.add(ids=ids[i:i+16], documents=docs[i:i+16], embeddings=_embed(docs[i:i+16], "doc"), metadatas=metas[i:i+16])
    print(f"Ingested {len(docs)} chunks from {len(set(m['source'] for m in metas))} files")
    return len(docs)


def retrieve(query, k=RAG_TOP_K):
    try:
        col = _collection()
        if col.count() == 0:
            return []
        r = col.query(query_embeddings=_embed([query], "query"), n_results=k)
        out = []
        for doc, dist, meta in zip(r["documents"][0], r["distances"][0], r["metadatas"][0]):
            sim = 1 - (dist / 2)          # unit vectors: dist = squared L2 in chroma, so cos = 1 - d/2
            if sim >= RAG_MIN_SIM:
                out.append({"text": doc, "source": meta.get("source"), "similarity": round(float(sim), 3)})
        return out
    except Exception as e:
        print("RAG error:", e)
        return []
