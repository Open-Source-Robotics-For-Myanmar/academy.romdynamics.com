
- Course အမျိုးအစာများသည် 00_api_services_containers/01_mongo_database/database_design/mongodb_database_design_v1/2025_Course Details_Flyer_v1.3.xlsx file တွင်အားလုံးစုစည်းထားသည်။ 

- module အလိုက် လေ့လာရတဲ့ diploma course အမျိုးအစားရှိသလို၊ 

- lessons နဲ့ပဲ ပေါ့ပါးစွာလေ့လာရတဲ့ module တစ်ခုတည်း course သီးသန့်လည်းရှိပါတယ်။ 

- course တိုင်းရဲ့ outline အသေးစိတ်တော့မပါဝင်သေးပေမယ့် ထပ်ထည့်ဖို့ နေရာလုပ်ထားပေးပါ။
---

Phase 6 note: course documents live in the `courses` collection of
`01_mongo_database`.
`00_api_services_containers/01_mongo_database/seed_courses.py` parses
each Markdown file in `database_design/mongodb_database_design_v1/01_courses/`
and `02_diploma_courses/` and seeds one MongoDB document per course.
`02_courses` calls the seeder on startup. The Admin panel writes new and edited
course Markdown files to those folders and immediately syncs the collection.
See `COURSE_EDITING.md` for the YAML front matter and outline format.
