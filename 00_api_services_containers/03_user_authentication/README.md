- student landing page ဖြစ်သော learn.romdynamics.com ကိုခေါ်ပြီး user က sign up လုပ်မည်။

- sign up လုပ်ရာတွင် google account authentication နှင့် 
- google account + password authentication နှစ်ခုထားပေးမည်ဖြစ်သည်။ 

အချက်အလက်များ

----

၊ google account + password authentication နှင့်အရင်လုပ်မည်ဖြစ်သော်လည်း password မေ့သွားပါက phone ဆက်၊ email ပို့နိုင်ရန်၊ user က request လုပ်နိုင်မည်။

Sign up လုပ်ရာတွင် ဒီအချက်အလက်များတောင်ခံ၇မည်။ 

Phone number 
Country 
Current Education or Professional Career 

စတဲ့အချက်အလက်တွေကိုတောင်းခံရမယ်။ ထပ်မံထည့်သွင်းပေးပါ။ 

00_api_services_containers/10_email_sender api သည်၊ user account sign up လုပ်သည့်အခါ email ပို့ပေးရန်ဖြစ်သည်။ 

သို့သော် အခုစမ်းသပ်သည့်အခါတွင် email မပို့သေးပဲ google account + password authentication နှင့်သာ တိုက်ရိုက်ဝင်ဦးမည်ဖြစ်သည်။်

user ၏ sign up , sign in, နှင့် password မှားရိုက်ပါက exponential growth ဖြစ် အချိန်စောင့်ခိုင်းမည်ဖြစ်သည်။ ထို log များကို 00_api_services_containers/01_mongo_database ရဲ့ login_history collection ထဲတွင်လည်းသိမ်းဆည့်ရမည်ဖြစ်ပြီး၊ 

00_api_services_containers/06_telegram_bot_monitoring_api_logs သို့လည်း noti တက်စေမည်ဖြစ်သည်။

- user_authentications တွင် user တစ်ယောက်သည် သူပိုင်ဆိုင်သော account ကို လက်ရှိ version တွင် email, previous password အသုံးပြုပြီး password reset ချနိုင်ရမည်။ database နဲ့လည်းတွဲပြီးအလုပ်လုပ်နေမှာဖြစ်ပါတယ်။ 
00_api_services_containers/06_telegram_bot_monitoring_api_logs သို့လည်း noti တက်စေမည်ဖြစ်သည်။