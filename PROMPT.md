-- Phase 1: development 

01_student_landing_webapp/README.md ကို ဖတ်ပါ။ 

00_api_services_containers/00_nginx_proxy 
00_api_services_containers/03_user_authentication 
00_api_services_containers/01_mongo_database
00_api_services_containers/08_telegram_bot_monitoring_api_logs

00_api_services_containers/00_nginx_proxy/README.md
00_api_services_containers/01_mongo_database/README.md 
00_api_services_containers/03_user_authentication/README.md 
00_api_services_containers/08_telegram_bot_monitoring_api_logs/README.md တိုကို ဖတ်ပြီး 

user, sign up, sign in, telegram notification ကိုသာစတင်စမ်းသပ်မည်ဖြစ်သည်။ 

စတင်လုပ်ဆောင်မည်ဖြစ်သည်။ git commit မတင်ပါနဲ့ 

redis cache မသုံးပါ။ 

containers များ၏ နာမည်နှင့် docker-compose မှာပါဝင်သောနာမည်တို့သည် 00_api_services_containers folder ထဲမှ သက်ဆိုင်ရာ folder name များကိုသာအသုံးပြုမည်ဖြစ်သည်။ container အပိုလုံးဝမသုံးရ သုံးဖို့ လိုအပ်ပါက ငါ့ကို ပြောပါ။


-- Phase 2: student_landing_webapp development 


01_student_landing_webapp/README.md ကိုဖတ်ပါ၊ ယခုအခါ landing page UI/UX Design စတင်ရေးသားမှာဖြစ်ပါတယ်။

UI/UX Design ဟာ Coursera လိုဖြစ်ရမှာဖြစ်ပြီး၊ current phase 2 မှာတော့ http://learn.romdynamics.com/ မှ course အချက်အလက်များကို ယူထားပြီး 00_api_services_containers/01_mongo_database အသုံးပြုကာ 

ပုံတွေလိုအပ်ပါက online မှရှာဖွေပြီးထည့်သွင်းပေးထားရမှာဖြစ်ပါတယ်။ 

မှတ်ချက်။   ။ http://learn.romdynamics.com/ ရဲ့ UI/UX Design ကိုလုံးဝအသုံးမပြုပါနဲ့။ Coursera Design ကိုသာယူသုံးပေးပါ။ ပြီးမှလိုအပ်ချက်ပေါ်မူတည်ပြီးပြင်ပါမယ်။ 


Phase 2 စတည်ဆောက်ရန်အတွက်၊ 

01_student_landing_webapp/README.md 
00_api_services_containers/01_mongo_database/README.md
00_api_services_containers/00_nginx_proxy/README.md
00_api_services_containers/02_courses/README.md 
00_api_services_containers/08_telegram_bot_monitoring_api_logs/README.md

01_student_landing_webapp သည် container တစ်လုံးအနေနဲ့ တက်လာရမှာဖြစ်ပါတယ်။



-- Phase 3: student_landing_webapp development 

Phase 3 မှာတော့ အခု hardcode လုပ်ထားတဲ့ courses တွေကို 00_api_services_containers/01_mongo_database/database_design/mongodb_database_design_v1/01_Courses_video_list.md နဲ့ 02_diploma_courses.md ထဲကိုထည့်ပါ။ 01_mongo_database/seed_courses.py က အဲဒီနှစ်ဖိုင်ကိုဖတ်ပြီး courses collection ထဲကို seed လုပ်ပါတယ်။ 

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

nginx proxy မှာ staging testing အတွက် studentportal.bynrobotics.com ကို HTTP port 80 ဖြင့် SSL မပါဘဲသုံးပါမယ်။

port 80 နဲ့ ပဲ ssl မပါပဲနဲ့ http နဲ့ သွားပါဦးမယ်။ 

production မှာတော့ learn.romdynamics.com နဲ့သွားပြီး https ssl 443 နဲ့သွားပါမယ်။ အာ့ဒီ setting ကို တစ်ချက်တည်းချိန်ထားလို့ရအောင်ပြင်ပေးပါလား



-- Phase 6: 

Wallet page ကိုသီးသန့်ခွဲထုတ်ပြီးပြပေးပါ။ animation ထည့်ပါ။ 

Coin အမျိုးအစား က 
Premium Credit Dingar အတိုကောက် (PCD) ဖြစ်ရပါမယ်။ 

00_api_services_containers/01_mongo_database မှာ database running ဖြစ်နေတဲ့အခါ courses data ကို MongoDB collections ထဲမှာရှိနေရပါမယ်။

00_api_services_containers/01_mongo_database/seed_courses.py ကနေ 01_Courses_video_list.md နဲ့ 02_diploma_courses.md ကို seed လုပ်တယ်ဆိုပါက 

login, logout, signup, တို့ကိုပြန်စစ်ပြီး၊ database နဲ့အလုပ်လုပ်နေသလားဆိုတာကို စစ်ဆေးပြီး database နဲ့ အလုပ်လုပ်နေအောင်ပြင်ဆင်ပါ။ 00_api_services_containers/03_user_authentication/README.md ဖတ်ပါ။ 

01_student_landing_webapp


-   00_api_services_containers/00_nginx_proxy
-   00_api_services_containers/01_mongo_database
-   00_api_services_containers/02_courses
-   00_api_services_containers/03_user_authentication
-   00_api_services_containers/04_courses_payments
-   00_api_services_containers/05_students_wallet
-   00_api_services_containers/07_premium_credit_dingar
-   00_api_services_containers/08_telegram_bot_monitoring_api_logs

ဒီအပိုင်းတွေပြီးအောင်လုပ်ပါ။ လိုအပ်တဲ့အချက်အလက်များတောင်းခံပါ။ 


00_api_services_containers/04_courses_payments/README.md ကိုလည်းဖတ်ပါ။ 

payment သွင်းဖို့အတွက် သီးသန့် page ထပ်လုပ်ပေးပါ။ user က course တစ်ခုကို နှိပ်လိုက်တာနဲ့ course ရဲ့ အချက်အလက်များ နှင့် စျေးနူန်းကို ယူဆောင်ပြီး payment page ထဲကို ရောက်ရှိသွားမှာဖြစ်ပါတယ်။ 

Pyament page ထဲကို တိုက်ရိုက်နှိပ်လို့မရအောင်လုပ်ထားပေးပါ။ course ကို ရွေးချယ်ပြီး ဝယ်ယူမှပဲ payment ထဲကိုသွားလို့ရရမယ်။ 



Phase 7 : 

02_admin_landing_webapp/README.md ကိုဖတ်ပြီး 02_admin_landing_webapp ကိုစတင် implement လုပ်ပါ။ 
ဒီ webapp သည် container တစ်လုံးအနေနဲ့ run နေရမှာဖြစ်ပါတယ်။ 




Phase 8 :

hermes desktop app ကိုဖွင့်လိုက်တာနဲ့ connecting ဆိုတဲ့ animation လေးပြပါတယ်။

ငါက အာ့လို animation ကိုလိုချင်တယ်။ အာ့ဒီ animation ကို 
ROM Learning Academy
Connecting 

ဆိုပြီး animation လုပ်ချင်တယ်။ ပထမဆုံး webapp ကို url ခေါလိုက်တာနဲ့ အာ့ကောင်တက်လာပြီး မှ portal ထဲကိုဝင်စေချင်တယ်။ 

studentportal, adminportal နှစ်ခုစလုံးမှာဖန်တီးပေးပါလား

Phase 9 : 

admin portal မှာ database backup file ကို download  ချနိုင်အောင်လုပ်ပေးပါ။ .json ဖြစ်ရမယ်နော်။ 

student, admin လို့ခွဲထားတာအဆင်ပြေပေမယ့် admin user က all နဲ့ backup လုပ်ချင်တဲ့အခါ နှစ်ခုလုံး backup ဆွဲပေးနိုင်ရမယ်။ ပြီးရင် download ခလုပ်နှိပ်စရာ မလိုပဲ browser က တန်းပြီးဆွဲပေးနိုင်ရမယ်၊ download ခလုပ်လည်းထည့်ပေးထားရမယ်။ 


~/Desktop/Git2/academy.romdynamics.com/00_api_services_containers/01_mongo_database/database_design/mongodb_database_design_v1

01_Courses_video_list.md
02_diploma_courses.md

Course outline အသေးစိတ်ရရှိပါပြီ။ database ထဲကိုစထည့်လို့ရပါပြီ။ အဓိကက Video နာမည်တွေပါ။ ဆိုတော့ Video name တွေကို course outline အနေနဲ့ထည့်ပေးရမှာဖြစ်ပါတယ်။ 


diploma_courses.md မှာတော့   module အလိုက် outline တွေကိုထပ်ပြီးပြပေးနိုင်ရမှာဖြစ်ပါတယ်။ 

ဒီ course outline တွေကို admin portal ကနေလည်း ပြင်ဆင်လို့ရရပါမယ်။ 


Phase 10: 

Student Portal မှာ userprofile page ထပ်ထည့်ရပါမယ်။
username နဲ့ password ကိုချိန်းရမယ်။ email လည်းချိန်းလို့ရရမယ်။ ကျန်တာတွေလည်းချိန်းလို့ရပါမယ်။
တစ်ခုခု modify လုပ်တဲ့အခါ password တောင်းပြီး ချိန်းရပါမယ်။ 
change တာတွေကိုလည်း database ထဲမှာ record ရှိရပါမယ်။ 

userprofile မှာ ပုံတင်လို့မရပေမယ့် icon လေးတော့ချိန်းခွင့်ပေးထားပါမယ်။ icons အမျိုးအစား ၁၅ မျိုးပေါ့ ကြိုက်တာထည့်နိုင်ပါတယ်။ 

ပြီးတော့အခု user account ဖွင့်လိုက်တာနဲ့ admin dashboard ပေါ်မှာ current user ဘယ်နှစ်ယောက်ဘာညာပြရမယ်။ 
user ကို manage လုပ်နိုင်ရမယ်၊ အခုက database ထဲမှာ user ရောက်နေပေမယ့် adminportal မှာ user မရှိဘူးပဲပြောနေတယ်။ 