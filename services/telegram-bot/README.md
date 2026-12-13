# $\color{#00c853}{\text{Telegram Bot Service}}$

Telegram notification၊ admin command နဲ့ student access စီမံမှုကို တာဝန်ယူရန် ရည်ရွယ်ထားသည်။ လက်ရှိအဆင့်မှာ `foundation` ဖြစ်ပြီး liveness API သာ ရေးထားသည်။

## $\color{red}{\text{Code နှင့် စတင်အလုပ်လုပ်ပုံ}}$

ဤ service တွင် `app.py` ဖိုင် မရှိပါ။ တကယ့် entrypoint သည် [app/main.py](app/main.py) ထဲက `app` object ဖြစ်သည်။ [Dockerfile](Dockerfile) သည် Python 3.12 နဲ့ `/app/.venv` ကို တည်ဆောက်ပြီး [requirements.txt](requirements.txt) မှ FastAPI နဲ့ Uvicorn ကို install လုပ်သည်။

1. Container စတင်ချိန်တွင် `uvicorn app.main:app --host 0.0.0.0 --port 8000` ကို run သည်။
2. Uvicorn က `app.main` ကို import လုပ်သဖြင့် `FastAPI(title="ROM Dynamics Learn — telegram-bot", root_path="/api/telegram-bot")` object တည်ဆောက်သည်။
3. `@app.get("/health", tags=["operations"])` က `health()` function ကို GET route အဖြစ် register လုပ်သည်။
4. Request ရောက်လျှင် `health()` က dictionary ပြန်ပေးပြီး FastAPI က JSON response အဖြစ်ပို့သည်။ Database query သို့မဟုတ် အခြား service သို့ API call မလုပ်ပါ။

## $\color{red}{\text{လက်ရှိ Workflow}}$

```mermaid
flowchart TD
    Start["Container စတင်ခြင်း"] --> Uvicorn["Uvicorn: app.main:app"]
    Uvicorn --> Init["app/main.py: FastAPI object တည်ဆောက်ခြင်း"]
    Init --> App["FastAPI app: GET /health register လုပ်ခြင်း"]
    Client["Client: GET /api/telegram-bot/health"] --> Proxy["Nginx: /api/telegram-bot/ prefix ဖယ်ခြင်း"]
    Proxy --> Route["telegram-bot:8000/health"]
    Probe["Docker HEALTHCHECK: GET localhost:8000/health"] --> Route
    App -.-> Route
    Route --> Health["health(): dictionary ပြန်ပေးခြင်း"]
    Health --> Json["HTTP 200: application/json"]
    Json --> Receiver["တောင်းဆိုသူထံ response ပြန်ပို့ခြင်း"]
    classDef structure fill:#eceff1,stroke:#607d8b,color:#102027;
    classDef constructor fill:#b3e5fc,stroke:#0288d1,color:#102027;
    classDef appClass fill:#1565c0,stroke:#0d47a1,color:#ffffff;
    classDef function fill:#c8e6c9,stroke:#388e3c,color:#102027;
    class Start,Uvicorn,Client,Proxy,Route,Probe,Json,Receiver structure;
    class Init constructor;
    class App appClass;
    class Health function;
```

အပြာသည် app object၊ အပြာနုသည် object တည်ဆောက်ခြင်း၊ အစိမ်းနုသည် function၊ မီးခိုးရောင်သည် request/response နဲ့ infrastructure ဖြစ်သည်။ Diagram သည် လက်ရှိ code ၏ flow ဖြစ်သည်။ Business workflow မပါသေးပါ။

## $\color{red}{\text{API လမ်းကြောင်းများ}}$

Default host base URL သည် `http://localhost:8080/api/telegram-bot` ဖြစ်သည်။ `.env` ထဲက `HTTP_PORT` ပြောင်းထားလျှင် `8080` ကို အစားထိုးပါ။

| Method | Container route | Nginx မှတစ်ဆင့် route | အလုပ် |
| --- | --- | --- | --- |
| GET | `/health` | `/api/telegram-bot/health` | Process liveness JSON |
| GET | `/docs` | `/api/telegram-bot/docs` | Swagger UI၊ Try it out |
| GET | `/redoc` | `/api/telegram-bot/redoc` | ReDoc API documentation |
| GET | `/openapi.json` | `/api/telegram-bot/openapi.json` | OpenAPI schema |

`/health` သည် ကိုယ်တိုင်ရေးထားသော endpoint ဖြစ်ပြီး ကျန် route များကို FastAPI က အလိုအလျောက်ပေးသည်။ `root_path` သည် proxy prefix ကို documentation/schema ထဲတွင် သိရှိစေသည်။ [Nginx configuration](../../infra/nginx/default.conf) က prefix ကိုဖြုတ်ပြီး service ထံပို့သည်။

Compose network ထဲက အခြား container များအတွက် base URL သည် `http://telegram-bot:8000` ဖြစ်သည်။ Service port `8000` ကို host သို့ publish မလုပ်ထားပါ။ Swagger UI ကို Nginx URL မှတစ်ဆင့် ဖွင့်ပါ။

## $\color{red}{\text{Health API ခေါ်ပုံ}}$

Request body၊ query/path parameter၊ Authorization header နဲ့ API key မလိုပါ။ Endpoint သည် data မရေးပါ။

```bash
# CLI — repository root မှ ခေါ်ပါ။
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
curl --fail-with-body -i http://localhost:8080/api/telegram-bot/health
```

ပုံမှန် response သည် `HTTP 200 OK`၊ `Content-Type: application/json` နဲ့ အောက်ပါ body ဖြစ်သည်။

```json
{
  "status": "ok",
  "service": "telegram-bot",
  "stage": "foundation"
}
```

| Field | Type | အဓိပ္ပာယ် |
| --- | --- | --- |
| `status` | string | Handler ပြန်ဖြေနိုင်လျှင် `ok` |
| `service` | string | `telegram-bot` service အမည် |
| `stage` | string | လက်ရှိ implementation အဆင့် `foundation` |

Response model ကို သီးခြားမသတ်မှတ်ထားသဖြင့် OpenAPI schema တွင် ဤ field များအတွက် typed response model မပါသေးပါ။

```bash
# CLI — OpenAPI schema ဖတ်ရန်
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
curl --fail-with-body http://localhost:8080/api/telegram-bot/openapi.json
```

## $\color{red}{\text{Error နှင့် Health Check အဓိပ္ပာယ်}}$

| အခြေအနေ | ရလဒ် |
| --- | --- |
| `GET /health` handler ပြန်ဖြေနိုင်ခြင်း | `200`, အထက်ပါ JSON |
| `POST /health` ကဲ့သို့ မသတ်မှတ်ထားသော method | `405`, `{"detail":"Method Not Allowed"}` |
| Service prefix အောက်ရှိ မရှိသော route | `404`, `{"detail":"Not Found"}` |
| Nginx က upstream service ကို မချိတ်ဆက်နိုင်ခြင်း | ပုံမှန်အားဖြင့် `502` proxy error၊ health JSON မဟုတ် |

Docker HEALTHCHECK သည် container အတွင်း `/health` ကို 10 စက္ကန့်တစ်ကြိမ် ခေါ်သည်။ Start period သည် 15 စက္ကန့်၊ command timeout သည် 3 စက္ကန့်၊ HTTP request timeout သည် 2 စက္ကန့် ဖြစ်သည်။ Proxy ကို မဖြတ်သဖြင့် Nginx ကောင်းမကောင်းကို ဤ check က မစစ်ပါ။

`ok` သည် PostgreSQL၊ Redis၊ Telegram သို့မဟုတ် business workflow အဆင်သင့်ဖြစ်ကြောင်း မဆိုလိုပါ။ Service သည် ၎င်းတို့ကို လက်ရှိ မချိတ်ဆက်ရသေးပါ။ Custom exception handler၊ authentication နဲ့ authorization မပါသေးပါ။

## $\color{red}{\text{Run နှင့် စစ်ဆေးခြင်း}}$

ပထမဆုံး setup နဲ့ `.env` ပြင်ဆင်ပုံကို [root README](../../README.md) တွင်ကြည့်ပါ။ `.env` ရှိပြီးနောက် အောက်ပါ command ဖြင့် stack ကို စတင်နိုင်သည်။

```bash
# CLI — container များစတင်ရန်
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
docker compose up --build -d
docker compose ps telegram-bot
docker compose logs --tail=50 telegram-bot
```

```bash
# Test — Nginx မှတစ်ဆင့် service အားလုံး၏ health နဲ့ OpenAPI စစ်ရန်
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
./scripts/smoke.sh
```

Container အတွင်း virtual environment ကို Dockerfile က ပြင်ဆင်ထားပြီးဖြစ်သည်။ Host Python ကို ဤ command များက မသုံးပါ။ Application code ပြင်ပြီးလျှင် image ကို ပြန် build လုပ်ရန်လိုသည်။

## $\color{red}{\text{ဆက်လက်တည်ဆောက်ရန်}}$

Telegram Bot API call၊ bot token configuration၊ polling/webhook၊ admin allowlist၊ user list၊ lock/unlock၊ channel invite နဲ့ exam command များ မရေးရသေးပါ။ ယခု container သည် FastAPI server သာ run သည်။ အဆိုပါ feature များအတွက် ခေါ်သုံးနိုင်သော API route မရှိသေးပါ။ စီစဉ်ထားသည့်စည်းမျဉ်းများကို [modify_idea.md](../../modify_idea.md) တွင် ကြည့်နိုင်သည်။
