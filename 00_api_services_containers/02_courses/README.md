
- Course အမျိုးအစာများသည် 00_api_services_containers/01_postgres_sql_database/database_design/postgresql_database_design_v1/2025_Course Details_Flyer_v1.3.xlsx file တွင်အားလုံးစုစည်းထားသည်။ 

- module အလိုက် လေ့လာရတဲ့ diploma course အမျိုးအစားရှိသလို၊ 

- lessons နဲ့ပဲ ပေါ့ပါးစွာလေ့လာရတဲ့ module တစ်ခုတည်း course သီးသန့်လည်းရှိပါတယ်။ 

- course တိုင်းရဲ့ outline အသေးစိတ်တော့မပါဝင်သေးပေမယ့် ထပ်ထည့်ဖို့ နေရာလုပ်ထားပေးပါ။
---

Phase 3 note: the course documents live in
`00_api_services_containers/01_postgres_sql_database/database_design/postgresql_database_design_v1/table.sql`.
`02_courses` executes that file on startup, so the retired `catalogue.json` is
no longer used. The table has four course documents; update `table.sql` (not
the Flutter app) to change course content.
