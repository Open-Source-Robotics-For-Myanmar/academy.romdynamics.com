# 10_email_sender

- Admin console (`02_admin_landing_webapp`) ၏ **Email** page မှ SMTP client setting များကို configure လုပ်သည်။
- Setting များကို `13_admin_mongo_database` ရှိ `email_settings` collection (document `_id: "smtp"`) တွင် သိမ်းသည်။
- MXroute အတွက် `academy@romdynamics.com` ကို default sender/username အဖြစ် ထည့်ထားသည်။ MXroute control panel မှ ရသော SMTP server hostname၊ port (587 STARTTLS သို့မဟုတ် 465 SSL/TLS) နှင့် mailbox password ကို admin console တွင် ဖြည့်ပါ။
- Password ကို API response တွင် ဘယ်တော့မှ ပြန်မပို့ပါ။ Admin console မှ ထပ်မံ save လုပ်ရာတွင် password လွတ်နေပါက မရှိပြီးသား password ကို ဆက်လက်သုံးသည်။
- Endpoints:
  - `GET /health` — service နှင့် admin DB အခြေအနေ
  - `GET /status` — password မပါသော setting status
  - `POST /send` — internal services အတွက် email ပို့ခြင်း (`to`, `subject`, `text`, optional `html`)
- Production တွင် service ကို public gateway မှ မဖော်ထုတ်ပါ။ Compose network အတွင်းမှသာ ခေါ်သည်။
