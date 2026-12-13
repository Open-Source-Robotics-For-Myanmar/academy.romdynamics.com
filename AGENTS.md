

# $\color{#00c853}{\text{ROM Dynamics Learn အစီအစဉ်}}$

## $\color{red}{\text{Web App}}$

`learn.romdynamics.com` ကို platform subdomain အဖြစ် သတ်မှတ်ထားသည်။

SignUp - Email - > Sign in  ----- >> Database record
Course ကိုဝယ်မယ်။ မဝယ်ခင် point အရင်ဝယ်ရမယ်။ ဝယ်ပြီဆိုရင် student member Database ထဲကို join မယ်။
MMQR - > ငွေဝင်မယ့် အစီအစဥ် - -> Telegram Noti - နဲ့၊ ( Payment ရောက်မရောက်ကို Manual လူကိုယ်တိုင်တိုက်စစ်မယ်။ ) user ဘက်မှာ course icon မှာ အဝိုင်းလေးလည်ပြီး waiting for admin approval ဆိုပြီးကျနေမယ်။
Payment  ရောက်တယ်ဆိုရင် admin လူကိုယ်တိုင် unlock လုပ်ပေးလိုက်ပါက၊ user သည် course icon အဝိုင်း မလည်တော့ပဲ ready ပြပြီး student user ကိုနှိပ် ခိုင်းပြီး ဝင်ရောက်ပါက telgram channel သင်ခန်းစာတွေရှိတဲ့ တန်းပြီး ဝင်ရောက်သွားမှာဖြစ်တယ်။
exam ဖြေမည်ဆိုပါက အာ့ဒီ  course icon ကိုပဲနှိပ်ပြီး take exam button  ကိုနှိပ်ပြီး telegram ကိုပဲ ရောက်လာကာ မေးခွန်းတောင်းဖြေဆိုမည့်စနစ်ဖြစ်သည်။



Telegram Bot -> Telegram Noti - > Locked, Unlock button ရှိမယ်။

Telegram Bot - > Current Users List ပြနိုင်ပြီးတော့ user တွေရဲ့  status, locked, unlock စနစ်တွေကိုဖွင့်ပေးနိုင်ရမယ်။

Telegram Bot - > Current Users List ပြနိုင်



သင်ခန်းစာ channel ကို telegram ကနေ တင်ပေးတာမျိုး ၊ လုပ်ရမယ်။





Payment မရောက်ဘူး ဂျင်းလာထည့်တာဆိုရင် student member locked ကျနေမည်။





Premium Credit Dingar ( 5% Credit ပြန်ရမယ်။ ) Premium Credit Dingar tuning ကို admin panel မှ API server သို့ ပို့နိုင်ရမယ်။

100,000 ဆိုရင် 1 Point - 5000 ရမယ်။

10 ကြိမ်ဆွဲရင် 1 point သို့မဟုတ် 2 point ရနိုင်တယ်။

Point လည်းဝယ်လို့ရမယ်။ Point ဝယ်မယ်ဆိုရင် telegram, facebook group ROMRobotics Point လှဲလှယ်ရေး group ရှိမယ်။

Point သီးသန့်ဝယ်မယ်ဆိုရင် 5000 ဖိုး တစ် point မဟုတ်ပဲ



100,000 - > 100 Point



## $\color{red}{\text{Application Pipeline}}$

App development pipeline တွင် modular ဖြစ်စေရန် container များစွာကို သုံးမည်။

### $\color{cyan}{\text{Application Containers}}$

01 webapp container
02 sigin, signup api container
03 credit point တွေကို စစ်ဆေးပေးတဲ့ container
04 lms management container တစ်လုံး
05 payment container တစ်လုံး
06 telegram bot သီးသန့် run တဲ့ container တစ်လုံး
07 credit point တွေရဲ့ ပေါက်စျေးကို ပြပေးတဲ့ container ( Premium Credit Digner Tuning လုပ်တဲ့ခလုပ်ကို admin panel ကနေ API Server ကိုလှမ်းပို့မယ့် ဟာ ထည့်ရမယ်။)
08 mining game container တစ်လုံး

### $\color{cyan}{\text{Management Containers}}$

01. nginx proxy container

02. database sql container
Postgressql

03. sql backup/ restore management container

04. blockchain container




block chain container ကိုမလုပ်သေးပါ။

container တစ်လုံး API project တစ်ခုဖြစ်တဲ့အတွက် specific folder တွေဆောက်ရပါမယ်။

idea modify တစ်ခုခုရှိခဲ့ပါက modify_idea.md တွင်ရေးသားပါ။

AGENTS.md ကိုဖတ်ပါ။ rom_dynamics_rules ကိုလည်းဖတ်ပါ။ လိုအပ်ပါက rom_dynamics_rules ကို git sub module ထားပြီး ဒီ project အတွက် သီးသန့် branch ခွဲကာ development  လုပ်ပါမယ်။

api ကို python နဲ့


Virtual environment ကို container နှင့် project folder တိုင်းမှာ တည်ဆောက်ပါ။ `.gitkeep` ထည့်ပြီး `requirements.txt` နဲ့ တည်ဆောက်ထားပါ။



## $\color{red}{\text{Version 1 - Initial Deployment}}$

Docker Compose ကို အသုံးပြုမည်။

Docker + FastAPI
- Modular Backend Services
- Next.js Frontend
- PostgreSQL
- Redis
- Nginx Reverse Proxy
- Telegram Bot

  ရိုးရှင်းစွာ Deploy လုပ်ပြီး စမ်းသပ်နိုင်မယ်။


## $\color{red}{\text{Version 2 - Scaling}}$

Kubernetes ကို အသုံးပြုမည်။

Kubernetes + Helm
- Independent Service Scaling
- Horizontal Pod Autoscaling
- Rolling Updates
- Service Discovery
- Ingress Controller
- Centralized Monitoring



## $\color{red}{\text{Mining Game}}$

Mining Game ကို web app နှင့် ခွဲထားသော သီးသန့် container တစ်လုံးဖြစ်စေမည်။ Web app မှ game ထဲသို့ ဝင်ရောက်ပြီး၊ point စုဆောင်း၊ ထည့်သွင်း၊ ထုတ်ယူခြင်းများကို service container မှတဆင့် လုပ်ဆောင်ရမည်။

New Year ညတွင် mining လုပ်ပြီး point များ စုဆောင်းနိုင်မည်။ မူလစည်းမျဉ်းအရ 10 ကြိမ်ဆွဲခြင်းအတွက် 1 point သို့မဟုတ် 2 point ရနိုင်သည်။

Web UI မှာ ROM Dynamics Learn အတွက် လိုက်ဖက်သော theme ကိုသုံးမည်။ Strong, engineering နှင့် scientific မျက်နှာပုံစံများကို ကိုယ်စားပြုရမည်။