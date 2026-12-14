-- Phase 1: development 

01_student_landing_webapp/README.md ကို ဖတ်ပါ။ 

00_api_services_containers/00_nginx_proxy 
00_api_services_containers/03_user_authentication 
00_api_services_containers/01_postgres_sql_database
00_api_services_containers/08_telegram_bot_monitoring_api_logs

00_api_services_containers/00_nginx_proxy/README.md
00_api_services_containers/01_postgres_sql_database/README.md 
00_api_services_containers/03_user_authentication/README.md 
00_api_services_containers/08_telegram_bot_monitoring_api_logs/README.md တိုကို ဖတ်ပြီး 

user, sign up, sign in, telegram notification ကိုသာစတင်စမ်းသပ်မည်ဖြစ်သည်။ 

စတင်လုပ်ဆောင်မည်ဖြစ်သည်။ git commit မတင်ပါနဲ့ 

redis cache မသုံးပါ။ 

containers များ၏ နာမည်နှင့် docker-compose မှာပါဝင်သောနာမည်တို့သည် 00_api_services_containers folder ထဲမှ သက်ဆိုင်ရာ folder name များကိုသာအသုံးပြုမည်ဖြစ်သည်။ container အပိုလုံးဝမသုံးရ သုံးဖို့ လိုအပ်ပါက ငါ့ကို ပြောပါ။


-- Phase 2: student_landing_webapp development 


01_student_landing_webapp/README.md ကိုဖတ်ပါ၊ ယခုအခါ landing page UI/UX Design စတင်ရေးသားမှာဖြစ်ပါတယ်။

UI/UX Design ဟာ Coursera လိုဖြစ်ရမှာဖြစ်ပြီး၊ current phase 2 မှာတော့ http://learn.romdynamics.com/ မှ course အချက်အလက်များကို ယူထားပြီး 00_api_services_containers/01_postgres_sql_database အသုံးပြုကာ 

ပုံတွေလိုအပ်ပါက online မှရှာဖွေပြီးထည့်သွင်းပေးထားရမှာဖြစ်ပါတယ်။ 

မှတ်ချက်။   ။ http://learn.romdynamics.com/ ရဲ့ UI/UX Design ကိုလုံးဝအသုံးမပြုပါနဲ့။ Coursera Design ကိုသာယူသုံးပေးပါ။ ပြီးမှလိုအပ်ချက်ပေါ်မူတည်ပြီးပြင်ပါမယ်။ 


Phase 2 စတည်ဆောက်ရန်အတွက်၊ 

01_student_landing_webapp/README.md 
00_api_services_containers/01_postgres_sql_database/README.md
00_api_services_containers/00_nginx_proxy/README.md
00_api_services_containers/02_courses/README.md 
00_api_services_containers/08_telegram_bot_monitoring_api_logs/README.md

01_student_landing_webapp သည် container တစ်လုံးအနေနဲ့ တက်လာရမှာဖြစ်ပါတယ်။



-- Phase 3: student_landing_webapp development 

Phase 3 မှာတော့ အခု hardcode လုပ်ထားတဲ့ courses တွေကို 00_api_services_containers/01_postgres_sql_database/database_design/postgresql_database_design_v1/table.sql ထဲကိုထည့်ပါ။ 

Mobile Phone , Tablet, Laptop Browser တို့မှ သုံးလို့ရအောင် UI,UX responsive ဖြစ်အောင် ဖန်တီးဖို့အတွက် အကောင်းဆုံး Flutter Material 3 ကိုသုံးပေးပါ။ Ref https://www.beercss.com/

ROM Dynamics Learn ဆိုတဲ့ နာမည်တွေကို အကုန်ဖြုတ်ပေးပါ။ 

Sign, Sign UP လုပ်လို့ရမယ့် feature စတင်အလုပ်လုပ်ရပါတော့မယ်။  အပေါ် Phase 1 မှာပြောခဲ့တာကို ပြန်ကြည့်ပါ။


-- Phase 4: Responsive UI and animation 

Google GCP UI တွေမှာအသုံးပြုတဲ့ material UI. လိုမျိုး တွေက ကျစ်လစ်ပြီး ဘယ် device မဆို resolution, aspects ratio ကောင်းကာင်းးနဲ့ responsive ဖြစ်တယ်။ အာ့လို UI components တွေက ဘယ်လိုရေးထားလဲ ငါ့အခု webapp ကို flutter နဲ့ရေးနေပါတယ်၊ ဒါပေမယ့ UI က size fix ဖြစ်နေပါတယ်။

အဲဒီလို UI တွေမှာ အဓိက နည်းပညာ ၄ ခု ပါဝင်ပါတယ်။

မင်း Flutter နဲ့ရေးနေတဲ့ Web App မှာ UI size တွေ Fixed ဖြစ်နေတယ်ဆိုရင် ပြဿနာက Flutter မဟုတ်ပါဘူး။ UI တည်ဆောက်တဲ့ Architecture နဲ့ Layout Strategy မှာ ပြဿနာရှိနေတာ ဖြစ်နိုင်ပါတယ်။
Design System    Color, Typography, Spacing, Radius စံသတ်မှတ်ချက်
Responsive Layout     Screen Width အလိုက် Layout ပြောင်းခြင်း
Adaptive Components     Device အလိုက် Component ပြောင်းခြင်း
Constraint-based Layout     Component ရဲ့ အရွယ်အစားကို Parent Space အပေါ် မူတည်စေခြင်း

Flutter ရဲ့ Official Documentation မှာလည်း Responsive နဲ့ Adaptive Design အတွက် ဒီနည်းလမ်းတွေကို အဓိကအကြံပြုထားပါတယ်

LayoutBuilder               Parent ရဲ့ available width / height ကိုတိုင်းတာပြီး Layout ပြောင်းပေးတယ်။
MediaQuery                   App window ရဲ့ လက်ရှိ dimensions ကို သိနိုင်တယ်။
Expanded / Flexible          ကျန်ရှိနေတဲ့ space ကို အချိုးကျ ခွဲဝေပေးတယ်။
GridView / Wrap             Screen အကျယ်အလိုက် Column အရေအတွက်နဲ့ Component နေရာချထားမှု ပြောင်းပေးတယ်။ စလုပ်ပါ။



-- Phase 5: 

nginx proxy မှာ , staging testing အတွက် ၊ studentportal.romdynamics.com ကိုသုံးပါမယ်။ 

port 80 နဲ့ ပဲ ssl မပါပဲနဲ့ http နဲ့ သွားပါဦးမယ်။ 

production မှာတော့ learn.romdynamics.com နဲ့သွားပြီး https ssl 443 နဲ့သွားပါမယ်။ အာ့ဒီ setting ကို တစ်ချက်တည်းချိန်ထားလို့ရအောင်ပြင်ပေးပါလား