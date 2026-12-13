# $\color{#00c853}{\text{အကြံပြုချက်နှင့် ဆုံးဖြတ်ရန်အချက်များ}}$

## $\color{red}{\text{Version 1 အခြေခံ}}$

- Application service တစ်ခုစီကို folder နဲ့ container သီးခြားခွဲထားသည်။ Telegram bot အတွက်လည်း FastAPI liveness endpoint ရှိပြီး polling နဲ့ command များကို နောက်အဆင့်တွင် ဖြည့်မည်။
- PostgreSQL တစ်လုံးကို စတင်သုံးပြီး service data ownership၊ migrations နဲ့ database role များကို business implementation အဆင့်တွင် ခွဲရန် အကြံပြုသည်။ Redis ကို queue/cache အတွက် ပြင်ဆင်ထားသော်လည်း ယခု မချိတ်ဆက်ရသေးပါ။
- `.venv` ၏ installed files များကို Git ထဲ မထည့်ဘဲ `.gitkeep` နဲ့ requirements.txt ကို ထည့်ထားသည်။ Docker build တွင် service တစ်ခုစီအတွက် virtual environment တည်ဆောက်သည်။
- Rules repository ကို ရှိပြီးသား commit တွင် submodule အဖြစ် pin လုပ်ထားသည်။ Rules ကို မပြင်ထားပါ။

## $\color{red}{\text{ငွေပေးချေမှုနှင့် Point စည်းမျဉ်းများ}}$

- `100,000 MMK → 100 points` ဝယ်ယူနှုန်းနဲ့ premium 5% တွက်ချက်ပုံကို ခွဲခြားသတ်မှတ်ရန်လိုသည်။ `1 Point - 5000` ဆိုသည့်အချက်နှင့် ဆက်စပ်ပုံ မရှင်းသေးသဖြင့် conversion ကို hardcode မလုပ်ထားပါ။
- Point top-up approval နဲ့ course enrollment approval ကို သီးခြား status အဖြစ်ထားရန် အကြံပြုသည်။ Point ဖြင့် course ဝယ်ပြီးနောက် admin approval ထပ်လိုမလို ဆုံးဖြတ်ရန် ကျန်သည်။
- Payment approval ကို transaction နဲ့ idempotency key ဖြင့်လုပ်ပြီး တစ်ကြိမ်ထက်ပို credit မတက်အောင် ကာကွယ်ရန်လိုသည်။ Admin action audit log ထားရန် အကြံပြုသည်။
- Telegram admin ကို server-side allowlist ဖြင့်စစ်ပြီး access အတွက် private channel invite ကို အချိန်ကန့်သတ်ထုတ်ပေးရန် အကြံပြုသည်။ Public permanent channel URL သည် lock/unlock ကို မကာကွယ်နိုင်ပါ။
- Mining reward၊ premium tuning နဲ့ exchange group integration ကို အဓိက payment/enrollment flow ပြီးမှ ဆက်တည်ဆောက်ရန် အကြံပြုသည်။ Blockchain ကို မတည်ဆောက်ထားပါ။

## $\color{red}{\text{Platform နာမည်}}$

Platform ကို ROM Dynamics Learn၊ domain ကို `learn.romdynamics.com`၊ Compose project ကို `rom-learn` ဟု သတ်မှတ်သည်။ ရှိပြီးသား database/user နဲ့ volume များကို `.env` override ဖြင့် ဆက်သုံးပြီး data migration မလိုအောင် ထိန်းထားသည်။ Fresh installation များအတွက် `learn` database/user နဲ့ `rom-learn` volume အမည်များကို သုံးသည်။
