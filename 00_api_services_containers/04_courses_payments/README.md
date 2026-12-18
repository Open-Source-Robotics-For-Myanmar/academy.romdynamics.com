- course payment သည်၊ 

student user မှ sigin ဝင်ရောက်ပြီးမှ payment လုပ်ဆောင်ရမည်ဖြစ်သည်၊ 

signin မဝင်ထားပါက sigin ဝင်ရောက်ရန်၊ 00_api_services_containers/03_user_authentication ကိုခေါ်ယူရမည်ဖြစ်ပြီး၊ 

payment အတွက် information ကိုပြပေးရမည်ဖြစ်သည်။ 

payment အတွက် information ကို 00_api_services_containers/04_courses_payments/payments_info ထဲက ပုံနှစ်ပုံကိုသာပြပေးမည်ဖြစ်ပါတယ်။ 

user သည်ငွေသွင်းပြီးပါက၊ payment successful ဖြစ်ကြောင်း 
transaction ID, နှင့် payment screenshot ပုံ upload တင်ပေးရပါမယ်။ 

Payment သွင်းပြီးပါက 00_api_services_containers/01_mongo_database ထဲက course_payments collection သို့ update လုပ်ကာ 

00_api_services_containers/08_telegram_bot_monitoring_api_logs ကို အသုံးပြုပြီး telegram bot သို့ admin ရဲ့ approval ကို တောင်းခံရမည်ဖြစ်သည်။ 

user approve ပေးသည့်အခါ ၊ 

00_api_services_containers/05_students_wallet ထဲသို့ premium credit digar ထည့်ပေးမည်ဖြစ်သည်။ 

ထည့်ပေးမည့် digar coin အရေအတွက်သည် ၊ 

00_api_services_containers/07_premium_credit_dingar ထဲရှိ သတ်မှတ်ထားသော currency amount နှင့် သာတွက်ချက်ပြီး 00_api_services_containers/01_mongo_database ရဲ့ wallet_rates collection ထဲထည့်ပေးထားသော amount သာဖြစ်ရမည်။  00_api_services_containers/05_students_wallet ထဲသို့ ထည့်ပေးရမည်ဖြစ်သည်။ 