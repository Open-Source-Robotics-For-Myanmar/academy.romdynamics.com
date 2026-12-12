



Online - WebApp



learning.romdynamics.com ( sub domain name ပြန်စဥ်းစားရန် )

Web App

SignUp - Email - > Sign in  ----- >> Database record
Course ကိုဝယ်မယ်။ မဝယ်ခင် point အရင်ဝယ်ရမယ်။ ဝယ်ပြီဆိုရင် student member Database ထဲကို join မယ်။
MMQR - > ငွေဝင်မယ့် အစီအစဥ် - -> Telegram Noti - နဲ့၊ ( Payment ရောက်မရောက်ကို Manual လူကိုယ်တိုင်တိုက်စစ်မယ်။ ) user ဘက်မှာ course icon မှာ အဝိုင်းလေးလည်ပြီး waiting for admin approval ဆိုပြီးကျနေမယ်။
Payment  ရောက်တယ်ဆိုရင် admin လူကိုယ်တိုင် unlock လုပ်ပေးလိုက်ပါက၊ user သည် course icon အဝိုင်း မလည်တော့ပဲ ready ပြပြီး student user ကိုနှိပ် ခိုင်းပြီး ဝင်ရောက်ပါက telgram channel သင်ခန်းစာတွေရှိတဲ့ တန်းပြီး ဝင်ရောက်သွားမှာဖြစ်တယ်။
exam ဖြေမည်ဆိုပါက အာ့ဒီ  course icon ကိုပဲနှိပ်ပြီး take exam button  ကိုနှိပ်ပြီး telegram ကိုပဲ ရောက်လာကာ မေးခွန်းတောင်းဖြေဆိုမည့်စနစ်ဖြစ်သည်။



Telegram Bot -> Telegram Noti - > Locked, Unlock button ရှိမယ်။

Telegram Bot - > Current Users List ပြနိုင်ပြီးတော့ user တွေရဲ့  status, locked, unlock စနစ်တွေကိုဖွင့်ပေးနိုင်ရမယ်။

Telegram Bot - > Current Users List ပြနိုင်



သင်ခန်းစာ channel ကို telegram ကနေ တင်ပေးတာမျိုး ၊ လုပ်ရမယ်။





Payment မရောက်ဘူး ဂျင်းလာထည့်တာဆိုရင် - student member locked ကျနေမှာ





Premium Credit Dingar ( 5 % Credit ပြန်ရမယ်။ )  Premium Credit Digner Tuning လုပ်တဲ့ခလုပ်ကို admin panel ကနေ API Server ကိုလှမ်းပို့မယ့် ဟာ ထည့်ရမယ်။

100,000 ဆိုရင် 1 Point - 5000 ရမယ်။

Mining Games နှင့်တွဲရန် ။  new year ညမှာ mining လုပ်ပြီး point တွေကိုစုလို့ရမယ်။

10 ကြိမ်ဆွဲရင် 1 point သို့မဟုတ် 2 point ရနိုင်တယ်။

Point လည်းဝယ်လို့ရမယ်။ Point ဝယ်မယ်ဆိုရင် telegram, facebook group ROMRobotics Point လှဲလှယ်ရေး group ရှိမယ်။

Point သီးသန့်ဝယ်မယ်ဆိုရင် 5000 ဖိုး တစ် point မဟုတ်ပဲ



100,000 - > 100 Point



-----------------------------------------------------------------------------------

app development pipline မှာ modular ဖြစ်အောင်  container များစွာသုံးမယ်။

Application Contaienrs

01 webapp container
02 sigin, signup api container
03 credit point တွေကို စစ်ဆေးပေးတဲ့ container
04 lms management container တစ်လုံး
05 payment container တစ်လုံး
06 telegram bot သီးသန့် run တဲ့ container တစ်လုံး
07 credit point တွေရဲ့ ပေါက်စျေးကို ပြပေးတဲ့ container ( Premium Credit Digner Tuning လုပ်တဲ့ခလုပ်ကို admin panel ကနေ API Server ကိုလှမ်းပို့မယ့် ဟာ ထည့်ရမယ်။)



managment containers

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


virtual env ကို container -> project folder တိုင်းမှာ တည်ဆောက်ပါ။ .gitkeep ထည့်ပြီး requirements.txt နဲ့ တည်ဆောက်ထားပါ။



---------------

Version 1 — Initial Deployment
Docker Compose

Docker + FastAPI
- Modular Backend Services
- Next.js Frontend
- PostgreSQL
- Redis
- Nginx Reverse Proxy
- Telegram Bot

  ရိုးရှင်းစွာ Deploy လုပ်ပြီး စမ်းသပ်နိုင်မယ်။


Version 2 — Scaling
Kubernetes

Kubernetes + Helm
- Independent Service Scaling
- Horizontal Pod Autoscaling
- Rolling Updates
- Service Discovery
- Ingress Controller
- Centralized Monitoring
