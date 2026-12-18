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

`database_design/mongodb_database_design_v1/01_courses/` နဲ့
`02_diploma_courses/` ထဲမှာ course တစ်ခုစီအတွက် Markdown file တစ်ခုစီထားပါတယ်။
`02_courses` startup မှာ `seed_courses.py` က YAML front matter နဲ့ video
outline ကိုဖတ်ပြီး MongoDB `courses` collection ထဲ sync လုပ်ပါတယ်။ Admin panel
ရဲ့ Courses page ကလည်း ဒီ file တွေကို တိုက်ရိုက်ဖန်တီး၊ ပြင်ဆင်နိုင်ပါတယ်။
Format နဲ့ required fields ကို `COURSE_EDITING.md` မှာ ကြည့်ပါ။

## assets_storage

00_api_services_containers/01_mongo_database/assets_storage သည်၊ ပုံများကိုသိမ်းဆည်းနိုင်ရန်ဖြစ်ပြီး၊ ပုံတွေသိမ်းဆည်းဖို့အတွက် MongoDB တွင် ပုံတွေရဲ့ path လမ်းကြောင်းကိုသာသိမ်းဆည်း load လုပ်ရန်ဖြစ်ပါတယ်။
