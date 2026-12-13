"""pricing service foundation; business endpoints are not implemented yet."""
from fastapi import FastAPI

app = FastAPI(title="ROM Dynamics Learn — pricing", root_path="/api/pricing")

@app.get("/health", tags=["operations"])
def health():
    """Liveness only; this does not assert database or integration readiness."""
    return {"status": "ok", "service": "pricing", "stage": "foundation"}
