MongoDB collections နဲ့ သူတို့မှာပါတဲ့ အချက်အလက်များ၊ ဆက်စပ်ပုံများ။

student data collection name
--------

users
auth_sessions
login_history
password_help_requests
profile_changes
courses
course_payments
payment_approvals
wallets
wallet_rates

management data collection name
----------

admins
admin_sessions
admin_login_history


## Course seeding

`seed_courses.py` က `database_design/mongodb_database_design_v1/` ထဲက
`01_Courses_video_list.md` နဲ့ `02_diploma_courses.md` ကိုဖတ်ပြီး `courses`
collection ထဲကို ကော့စ်တစ်ခုချင်းစီ seed လုပ်ပါတယ်။ `02_courses` က startup
မှာ ခေါ်ယူပြီး၊ ရှိပြီးသား outline တွေကို မပျက်စေဘဲ idempotent ဖြစ်ပါတယ်။

## assets_storage

00_api_services_containers/01_mongo_database/assets_storage သည်၊ ပုံများကိုသိမ်းဆည်းနိုင်ရန်ဖြစ်ပြီး၊ ပုံတွေသိမ်းဆည်းဖို့အတွက် MongoDB တွင် ပုံတွေရဲ့ path လမ်းကြောင်းကိုသာသိမ်းဆည်း load လုပ်ရန်ဖြစ်ပါတယ်။
