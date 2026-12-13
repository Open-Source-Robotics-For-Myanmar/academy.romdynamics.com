"""credits service foundation; business endpoints are not implemented yet."""
from fastapi import FastAPI

app = FastAPI(title="ROM Dynamics Learn — credits", root_path="/api/credits")

@app.get("/health", tags=["operations"])
def health():
    """Liveness only; this does not assert database or integration readiness."""
    return {"status": "ok", "service": "credits", "stage": "foundation"}
