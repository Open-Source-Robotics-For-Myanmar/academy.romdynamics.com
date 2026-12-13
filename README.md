# $\color{#00c853}{\text{ROM Dynamics Learn}}$

Platform နာမည်သည် **ROM Dynamics Learn** ဖြစ်ပြီး domain သည် `learn.romdynamics.com` ဖြစ်သည်။ စာတန်းမှာ *Learn. Build. Discover.* ဖြစ်သည်။ DNS/HTTPS configuration ကို deploy အဆင့်တွင် ချိတ်ဆက်ရန်လိုသည်။

Version 1 အတွက် Docker Compose အခြေခံ project ဖြစ်သည်။ Next.js စာမျက်နှာ၊ FastAPI service ခြောက်ခု၏ liveness endpoint၊ PostgreSQL၊ Redis၊ Nginx နဲ့ backup/restore container ပါဝင်သည်။ Business workflow များ မရေးရသေးပါ။

## $\color{red}{\text{စတင်အသုံးပြုခြင်း}}$

Docker Engine နဲ့ Docker Compose လိုအပ်သည်။ `.env` ထဲက password ကို ပြောင်းပြီး run ပါ။

```bash
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
git submodule update --init --recursive
cp .env.example .env
# .env ထဲတွင် POSTGRES_PASSWORD ကို ပြောင်းပါ။
docker compose up --build -d
docker compose ps
```

Frontend ကို `http://localhost:8080` မှာ ကြည့်နိုင်သည်။ Local host ကိုသာ bind လုပ်ထားသည်။ Public deployment အတွက် domain၊ HTTPS နဲ့ production configuration ထပ်ဖြည့်ရန်လိုသည်။

## $\color{red}{\text{ဖွဲ့စည်းပုံ}}$

| Folder | တာဝန် |
| --- | --- |
| `webapp` | Next.js frontend |
| [services/auth](services/auth/README.md) | Email signup/signin အတွက် နေရာ |
| [services/credits](services/credits/README.md) | Wallet နဲ့ point ledger အတွက် နေရာ |
| [services/lms](services/lms/README.md) | Course၊ enrollment နဲ့ access အတွက် နေရာ |
| [services/payments](services/payments/README.md) | MMQR request နဲ့ manual approval အတွက် နေရာ |
| [services/telegram-bot](services/telegram-bot/README.md) | Telegram notification နဲ့ admin command အတွက် နေရာ |
| [services/pricing](services/pricing/README.md) | Point rate နဲ့ premium credit setting အတွက် နေရာ |
| `infra/nginx` | Reverse proxy |
| `infra/backup` | PostgreSQL backup/restore |
| `rom_dynamics_rules` | Git submodule အဖြစ် documentation rules |

Service တစ်ခုချင်းစီတွင် သီးခြား Dockerfile၊ requirements.txt နဲ့ `.venv/.gitkeep` ပါသည်။ Image အတွင်း `/app/.venv` ကို တည်ဆောက်ထားသည်။ Local development အတွက် Python 3.12 လိုအပ်ပြီး `scripts/bootstrap-venvs.sh` ကို အသုံးပြုနိုင်သည်။

`/api/{service}/health` သည် process liveness ကိုသာပြသည်။ Database သို့မဟုတ် Telegram ချိတ်ဆက်ပြီးကြောင်း မဆိုလိုပါ။ API docs သည် `/api/{service}/docs` ဖြစ်သည်။ Backend များကို database နဲ့ မချိတ်ဆက်ရသေးပါ။ Telegram bot polling မစရသေးပါ။

## $\color{red}{\text{စစ်ဆေးခြင်း}}$

```bash
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
./scripts/smoke.sh
# သီးခြား test database များဖြင့် backup/restore စစ်ရန်
./scripts/test-backup.sh
```

## $\color{red}{\text{Backup နှင့် Restore}}$

Backup ကို host ရှိ `backups/` ထဲတွင် သိမ်းသည်။ Git ထဲ မထည့်ပါ။ ယခုအဆင့်တွင် manual run ဖြစ်ပြီး schedule နဲ့ offsite copy မပါသေးပါ။ Restore သည် target database ထဲရှိ matching objects များကို အစားထိုးသည်။ Application ကိုရပ်ပြီး မှန်ကန်သော dump ဖိုင်ကို ရွေးပါ။

```bash
cd /home/mr_robot/Desktop/Git2/academy.romdynamics.com
docker compose --profile maintenance run --rm backup backup
# FILE.dump ကို တကယ့် backup ဖိုင်နာမည်ဖြင့် အစားထိုးပါ။
docker compose --profile maintenance run --rm -e CONFIRM_RESTORE=yes backup restore /backups/FILE.dump
```

## $\color{red}{\text{ဆက်လက်တည်ဆောက်ရန်}}$

Email authentication နဲ့ migrations → point ledger → manual payment approval → enrollment/access → Telegram admin integration အစဉ်လိုက် ဆက်တည်ဆောက်မည်။ Mining game၊ blockchain နဲ့ Kubernetes မပါသေးပါ။ ဆုံးဖြတ်ရန်လိုသည့် business rules ကို `modify_idea.md` တွင် ဖော်ပြထားသည်။

## $\color{red}{\text{Learn နာမည်သို့ ပြောင်းခြင်း}}$

Compose project name သည် `rom-learn` ဖြစ်သည်။ ရှိပြီးသား PostgreSQL database/user ကို နာမည်ပြောင်းရန် မလိုပါ။ လက်ရှိ `.env` မှ credential များကို ထိန်းထားပါ။ အဟောင်းမှပြောင်းရာတွင် `.env.example` ဖြင့် `.env` ကို အစားမထိုးပါနှင့်။

ရှိပြီးသား installation အတွက် `.env` တွင် `POSTGRES_VOLUME_NAME=rom-academy_postgres-data`၊ `REDIS_VOLUME_NAME=rom-academy_redis-data` နဲ့ `DATA_VOLUMES_EXTERNAL=true` ထားပြီး volume အဟောင်းများကို ပြန်သုံးနိုင်သည်။ Fresh installation တွင် `.env.example` default များကို သုံးပါ။

အဟောင်းကို backup ယူပြီး `docker compose -p rom-academy down` ဖြင့် ရပ်ကာ `docker compose up --build -d` ဖြင့် အသစ်ကိုစပါ။ `down -v` မသုံးပါနှင့်။ PostgreSQL volume တစ်ခုကို instance နှစ်ခု တစ်ပြိုင်နက် မချိတ်ပါနှင့်။

ဤစာမျက်နှာရှိ `cd` command များသည် လက်ရှိ workspace folder အမည်ကို ရည်ညွှန်းသည်။ Local folder နဲ့ GitHub repository အမည်ကို မပြောင်းရသေးပါ။
