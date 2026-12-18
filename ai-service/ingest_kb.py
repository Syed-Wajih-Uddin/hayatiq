"""Build the RAG vector store from knowledge/*.md|txt. Run once, and again whenever you add files.
Requires Ollama running with: ollama pull nomic-embed-text"""
import rag
rag.ingest()
