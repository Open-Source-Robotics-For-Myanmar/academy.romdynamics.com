"""payments service foundation; business endpoints are not implemented yet."""
from fastapi import FastAPI

app = FastAPI(title="ROM Dynamics Learn — payments", root_path="/api/payments")

@app.get("/health", tags=["operations"])
def health():
    """Liveness only; this does not assert database or integration readiness."""
    return {"status": "ok", "service": "payments", "stage": "foundation"}
