- student landing page ဖြစ်သော learn.romdynamics.com ကိုခေါ်ပြီး user က sign up လုပ်မည်။

- sign up လုပ်ရာတွင် google account authentication နှင့် 
- google account + password authentication နှစ်ခုထားပေးမည်ဖြစ်သည်။ 


00_api_services_containers/10_email_sender api သည်၊ user account sign up လုပ်သည့်အခါ email ပို့ပေးရန်ဖြစ်သည်။ 

သို့သော် အခုစမ်းသပ်သည့်အခါတွင် email မပို့သေးပဲ google account + password authentication နှင့်သာ တိုက်ရိုက်ဝင်ဦးမည်ဖြစ်သည်။်

user ၏ sign up , sign in, နှင့် password မှားရိုက်ပါက exponential growth ဖြစ် အချိန်စောင့်ခိုင်းမည်ဖြစ်သည်။ ထို log များကို 00_api_services_containers/01_postgres_sql_database ထဲတွင်လည်းသိမ်းဆည့်ရမည်ဖြစ်ပြီး၊ 

00_api_services_containers/06_telegram_bot_monitoring_api_logs သို့လည်း noti တက်စေမည်ဖြစ်သည်။

