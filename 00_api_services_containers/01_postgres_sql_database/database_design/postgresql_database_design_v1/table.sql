-- Applied by PostgreSQL on first initialization and by 02_courses on upgrades.
-- Keep all migrations repeatable for existing volumes.

CREATE TABLE IF NOT EXISTS "01_user_authentication_table" (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name text NOT NULL,
    email text NOT NULL,
    password_hash text,
    google_id text,
    role text NOT NULL DEFAULT 'STUDENT' CHECK (role IN ('STUDENT', 'ADMIN')),
    is_active boolean NOT NULL DEFAULT TRUE,
    email_verified_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE "01_user_authentication_table"
    ADD COLUMN IF NOT EXISTS phone_number text,
    ADD COLUMN IF NOT EXISTS country text,
    ADD COLUMN IF NOT EXISTS education_or_career text,
    ADD COLUMN IF NOT EXISTS icon text;

CREATE TABLE IF NOT EXISTS "24_user_profile_change_table" (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id bigint NOT NULL REFERENCES "01_user_authentication_table"(id) ON DELETE CASCADE,
    field text NOT NULL,
    old_value text,
    new_value text,
    changed_by text NOT NULL DEFAULT 'STUDENT',
    ip_address text,
    user_agent text,
    changed_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS profile_change_user
    ON "24_user_profile_change_table"(user_id, changed_at DESC);

CREATE TABLE IF NOT EXISTS "23_password_help_requests" (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id bigint NOT NULL REFERENCES "01_user_authentication_table"(id),
    contact_via text NOT NULL CHECK (contact_via IN ('phone','email')),
    requested_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS ux_01_user_authentication_email
    ON "01_user_authentication_table" (lower(email));

CREATE UNIQUE INDEX IF NOT EXISTS ux_01_user_authentication_google_id
    ON "01_user_authentication_table" (google_id)
    WHERE google_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS "21_user_login_history_table" (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id bigint REFERENCES "01_user_authentication_table"(id) ON DELETE SET NULL,
    email text NOT NULL,
    event text NOT NULL CHECK (event IN ('SIGNUP', 'SIGNUP_FAILED', 'SIGNIN', 'SIGNIN_FAILED')),
    success boolean NOT NULL,
    failure_reason text,
    ip_address inet,
    user_agent text,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS ix_21_user_login_history_email_created
    ON "21_user_login_history_table" (email, created_at DESC);

CREATE INDEX IF NOT EXISTS ix_21_user_login_history_user_created
    ON "21_user_login_history_table" (user_id, created_at DESC);

ALTER TABLE "21_user_login_history_table"
    DROP CONSTRAINT IF EXISTS "21_user_login_history_table_event_check";
ALTER TABLE "21_user_login_history_table"
    ADD CONSTRAINT "21_user_login_history_table_event_check" CHECK (
        event IN ('SIGNUP','SIGNUP_FAILED','SIGNIN','SIGNIN_FAILED','LOGOUT',
                  'PASSWORD_RESET','PASSWORD_RESET_FAILED')
    );

CREATE TABLE IF NOT EXISTS "22_auth_sessions" (
    id uuid PRIMARY KEY,
    user_id bigint NOT NULL REFERENCES "01_user_authentication_table"(id) ON DELETE CASCADE,
    expires_at timestamptz NOT NULL,
    revoked_at timestamptz
);
CREATE INDEX IF NOT EXISTS active_session_user ON "22_auth_sessions"(user_id) WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS "02_course_table" (
    slug text PRIMARY KEY,
    data jsonb NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);


-- Rates are versioned. A checkout keeps the exact rate quoted to the student.
CREATE TABLE IF NOT EXISTS "07_student_wallet_currency" (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    mmk_per_pcd numeric(16,4) NOT NULL CHECK (mmk_per_pcd > 0),
    set_by bigint REFERENCES "01_user_authentication_table"(id),
    created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO "07_student_wallet_currency"(mmk_per_pcd)
SELECT 5000 WHERE NOT EXISTS (SELECT 1 FROM "07_student_wallet_currency");

CREATE TABLE IF NOT EXISTS "04_courses_payment_table" (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id bigint NOT NULL REFERENCES "01_user_authentication_table"(id),
    course_slug text NOT NULL REFERENCES "02_course_table"(slug),
    course_title text NOT NULL,
    fee jsonb NOT NULL,
    amount_mmk bigint NOT NULL CHECK (amount_mmk > 0),
    rate_id bigint NOT NULL REFERENCES "07_student_wallet_currency"(id),
    pcd numeric(24,4) NOT NULL CHECK (pcd > 0),
    transaction_id text,
    screenshot_path text,
    status text NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT','PENDING','APPROVED','REJECTED')),
    created_at timestamptz NOT NULL DEFAULT now(),
    submitted_at timestamptz,
    CHECK (status = 'DRAFT' OR (transaction_id IS NOT NULL AND screenshot_path IS NOT NULL AND submitted_at IS NOT NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS payment_reference ON "04_courses_payment_table"(lower(transaction_id));
CREATE INDEX IF NOT EXISTS payment_user ON "04_courses_payment_table"(user_id, submitted_at DESC);

CREATE TABLE IF NOT EXISTS "05_admin_payment_approval_table" (
    payment_id uuid PRIMARY KEY REFERENCES "04_courses_payment_table"(id),
    admin_id bigint REFERENCES "01_user_authentication_table"(id),
    telegram_user_id bigint,
    CHECK (num_nonnulls(admin_id, telegram_user_id) = 1),
    decision text NOT NULL CHECK (decision IN ('APPROVED','REJECTED')),
    reviewed_at timestamptz NOT NULL DEFAULT now()
);

-- One credit per payment. Balance is the sum of posted ledger entries.
CREATE TABLE IF NOT EXISTS "06_student_wallet_table" (
    payment_id uuid PRIMARY KEY REFERENCES "04_courses_payment_table"(id),
    user_id bigint NOT NULL REFERENCES "01_user_authentication_table"(id),
    pcd numeric(24,4) NOT NULL CHECK (pcd > 0),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS wallet_student ON "06_student_wallet_table"(user_id, created_at DESC);

-- 2025_Course Details_Flyer_v1.3.xlsx
-- Individual flyers supply duration and fees (MMK). The sheet1 field preserves the overview listing.
INSERT INTO "02_course_table" (slug, data) VALUES
('robotics-engineering', '{
  "slug": "robotics-engineering",
  "course_id": "001",
  "title": "Professional Robotic Engineering Diploma",
  "category": "Robotics",
  "duration": "1 year",
  "summary": "Build a foundation in robot software, embedded systems and autonomous navigation.",
  "fees": [
    {
      "mode": "In Campus Class",
      "amount": 800000,
      "basis": "month"
    },
    {
      "mode": "Online Live Class",
      "amount": 500000,
      "basis": "month"
    },
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 350000,
      "basis": "month"
    }
  ],
  "modules": [
    "Linux",
    "Advanced C++",
    "ROS 2 Basic & Intermediate",
    "Build Autonomous Mobile Robot (AMR) Simulation",
    "Embedded Programming C, C++",
    "ROS 2 SLAM",
    "SLAM Tuning Guide and Cartographer",
    "Navigation 2 Algorithm",
    "Using Industrial Mobile Robot",
    "micro ROS"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Professional Robotics Engineering Diploma သည် Electronic, Mechatronic, Computer Engineer, Computer Science စတဲ့ကျောင်းသား/သူ များနှင့် အဓိက သက်ဆိုင်ပြီး Robotics Engineer တစ်ယောက်အဖြစ်ရပ်တည်နိုင်မယ့် Course တစ်ခုဖြစ်ပါတယ်။ \n\nDiploma Certification သည် 1 Year ကြာမြင့်မှာဖြစ်ပြီး စက်မှုလုပ်ငန်းများတွင် အသုံးပြုသော autonomous mobile robot နှင့် စာတွေ့လက်တွေ့ လေ့လာကြရမှာဖြစ်ပါတယ်။\t \n\nFrom other fields of studies, would take more learning curves that depend on existing knowledge\n\nအခြေခံလုံး၀မရှိလို့ စိတ်ပူစရာမလိုပါဘူး ကျွန်တော်တို့ အခု သင်ကြားပေးမယ့် “Robotics Engineering Professional Career Pathway Program ”ဟာဆိုရင် နိုင်ငံတကာမှာ သင်ကြားပေးနေတဲ့ အကောင်းဆုံး သင်ရိုးတွေကို ပေါင်းစပ်ပြီး AI & Robotics Field မှာ ဆယ်စုနှစ်ကြာ Experience ရှိတဲ့ ဆရာကနေ  Basic ကနေစပြီး တစ်ပိုင်းချင်းစီအလိုက်ကို စာတွေ့လက်တွေ့ ညီမျှအောင် စနစ်တကျ သေချာရေးဆွဲသင်ကြားပေးတဲ့ Program တစ်ခုဖြစ်ပါတယ်။ ပုံမှန် Robotics Engineering ပညာရပ်တွေကို နိုင်ငံခြားမှာ သွားရောက်လေ့လာမယ်ဆိုရင် အချိန်အားဖြင့် ၅နှစ်၀န်းကျင်ကြာမှာ ဖြစ်ပြီး ဘာသာစကားအခက်အခဲလည်းများစွာရှိနိုင်ပါတယ် ဒီလို Problem တွေကို ကိုယ်တိုင်ကြုံတွေ့ခံစားဖူးပြီးလို့ နောင်လာနောက်သား လူငယ်များ အချိန်ကုန်မှုသက်သာအောင် 12လ နဲ့ သင်ကြားနိုင်မယ့် Program ကို ရေးဆွဲသင်ကြားပေးခြင်းဖြစ်ပါတယ် ...",
  "audience": "> ငယ်စဉ်ကတည်းက Electronic Hardware တွေကို စမ်းသပ်ရတာ ဝါသနာပါသူတွေ၊ \n> တကယ့် Robotics ရဲ့ Automation စနစ်အလုပ်လုပ်ပုံကို အသေးစိတ်လေ့လာလိုသူတွေ၊  \n> Robotics ဆိုင်ရာ ဘာသာရပ်တွေကို နိုင်ငံခြားမှာ သွားရောက်ပြီး ပညာသင်ဖို့ ကြိုးစားနေသူများ \n> Robot တစ်ရုပ်ကို ကိုယ်တိုင်ကိုယ်ကျ ဖန်တီးပြီး နိုင်ငံအရပ်ရပ်မှာ သေချာ Professional ကျကျ သွားရောက်လုပ်ကိုင်ချင်သူများ \n> AI & Developer နယ်ပယ်မှာ Level တစ်ခုရှိပြီးတော့ Robotics ပညာရပ်တွေကို နောက်ထပ် Skills  တစ်ခုအနေနဲ့ ထပ်ဖြည့်လိုသူများ \n> နိုင်ငံတကာက ပြတဲ့ Robotics ဆိုင်ရာနည်းပညာပြပွဲတွေကို ငယ်စဉ်ကတည်းက ကြည့်ရတာ ဝါသနာပါပြီး ကိုယ်တိုင်လည်း ဒီလို နေရာမှာ ပါ၀င်ပြသခွင့်ရဖို့ စိတ်ကူးအိမ်မက်ရှိသူများ  ဆိုတက်ရောက်နိုင်ပါတယ် အဓိကကတော့ နည်းပညာနယ်ပယ်ကို စိတ်၀င်စားပြီး ကိုယ်တိုင်က ဒီ‌လို အိမ်မက်တွေကိုအကောင်အထည်ဖော်ချင်တဲ့ မည်သူမဆို တက်ရောက်နိုင်ပါတယ်",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "ROM Robotics",
    "website": "www.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Robotics Diploma",
    "duration": "12 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 350000,
        "remark": "per module"
      },
      {
        "label": "ZOOM Class",
        "amount": 500000,
        "remark": "per months"
      },
      {
        "label": "In-Campus",
        "amount": 800000,
        "remark": "per months"
      }
    ]
  },
  "course_details": "နိုင်ငံခြားမှာ သိန်းရာချီပေးမှ သင်ကြားခွင့်ရမယ့် Robotics Engineering ဘာသာရပ်တွေကို \nမြန်မာနိုင်ငံမှာတင် Professional Robotics Engineer ဖြစ်နိုင်မယ့် အခွင့်အရေးဖြစ်ပါတယ်။\nRobot တစ်ရုပ်ဖန်တီးဖို့ လိုအပ်တဲ့ Subject 10ခုကို တစ်ပိုင်းချင်းစီအလိုက် Experience အားဖြင့်\n10စုနှစ်‌ကျော်ရှိတဲ့ ဆရာက သေချာစနစ်တကျ Roadmap ရေးဆွဲပြီးသင်ကြားပေးတာဖြစ်လို့....\nဒီProgram ကို တက်ရောက်ပြီးပါက သင့်အနေနဲ့ Robotics Engineering နယ်ပယ်မှာ Professional \nဆန်ဆန် အဘက်ဘက်မှ တွေးခေါ်ပြီး လုပ်ကိုင်နိုင်တဲ့ Robotics Engineerတစ်ယောက်အဖြစ်\nရပ်တည်နိုင်မှာဖြစ်ပါတယ် More Details >> ကျောဘက်သို့"
}'::jsonb),
('ai-engineering', '{
  "slug": "ai-engineering",
  "course_id": "002",
  "title": "Professional AI Engineering Diploma",
  "category": "Artificial Intelligence",
  "duration": "1 year",
  "summary": "A structured pathway into mathematical foundations and applied AI systems.",
  "fees": [
    {
      "mode": "In Campus Class",
      "amount": 800000,
      "basis": "month"
    },
    {
      "mode": "Online Live Class",
      "amount": 500000,
      "basis": "month"
    },
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 350000,
      "basis": "month"
    }
  ],
  "modules": [
    "Mathematics Foundations: Linear algebra, calculus, probability, and optimization for AI.",
    "Core AI & ML: Machine learning, deep learning, and intelligent agent basics.",
    "Advanced AI: NLP, computer vision, and reinforcement learning techniques.",
    "Agent-Based AI: Multi-agent systems, autonomous agents, and real-world AI applications."
  ],
  "availability": "temporarily_closed",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Machine learning, deep learning, NLP, computer vision စတဲ့ AI domains ကို လက်တွေ့ projects တွေ လုပ်ပြီးလေ့လာရမှာဖြစ်သလို၊ \nAI model design, optimization, decision-making စသည့် လေ့လာမှုတွေမှ  တစ်ဆင့် သင်္ချာ၊ logic နှင့် critical thinking skills တွေလည်းပိုပြီးအားကောင်းလာမှာဖြစ်ပါတယ်။အခြေခံမှစပြီး autonomous agents, agent-based simulation, decision-making systems တို့ကို လေ့လာနိုင်ပြီး, industry-ready AI engineer အဖြစ် career transition လုပ်နိုင်ဖို့ရည်ရွယ်ပါတယ်။",
  "audience": "Programming နဲ့ Computer Background ရှိသူများ\nPython, C++, Java စတဲ့ programming knowledge ရှိသူ\nSoftware development, web development, database management အတွေ့အကြုံရှိသူ\nIT, software, data, engineering field မှ AI/ML Field ထဲသို့ကူးပြောင်းချင်သူ\nAI/ML engineer, data scientist, AI researcher တို့မှာ professional career အဖြစ် အသက်မွေးချင်သူ\nRobotics, NLP, computer vision, autonomous systems စတဲ့ projects တွင် လက်တွေ့ လေ့လာချင်သူ\nNew AI model, autonomous agent, multi-agent system တို့တွင် စမ်းသပ်၊ ဖန်တီးချင်သူ",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "AI Diploma",
    "duration": "6 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 350000,
        "remark": "per module"
      },
      {
        "label": "ZOOM Class",
        "amount": 500000,
        "remark": "per month"
      }
    ]
  },
  "course_details": "ဒီသင်တန်းမှာ Algebra, Calculus, Probability စသည့် mathematical foundations ကို အစမှ စတင် သင်ကြားပေးတာဖြစ်ပါတယ်။\nအခြေခံမရှိသူ၊ သင်္ချာနဲ့ အားနည်းသူများလည်း AI Algorithm တည်ဆောက်ပုံ concepts ကို နားလည်နိုင်အောင် သင်ကြားပေးပါတယ်။ AI Engineer တစ်ယောက်အတွက် မရှိမဖြစ်လိုအပ်တဲ့ Python Programming Skills ကိုလည်း ထည့်သွင်းသင်ကြားပေးမှာဖြစ်ပြီး။ သင်တန်းအစပိုင်းမှာ math concept အသစ်တွေကို လေ့လာပြီး လက်တွေ့ AI application တွေမှာ အသုံးချနိုင်အောင် လေ့လာကြရမှာပါ။"
}'::jsonb),
('robotics-engineering-second-year', '{
  "slug": "robotics-engineering-second-year",
  "course_id": "003",
  "title": "Professional Robotic Engineering Diploma (Second Year)",
  "category": "Robotics",
  "duration": "1 year",
  "summary": "Study 3D SLAM, digital signal processing, control theory and AI in robotics.",
  "fees": [],
  "modules": [
    "3D SLAM",
    "Digital Signal Processing",
    "Control Theory",
    "AI in Robotics"
  ],
  "availability": "coming_soon",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "learning_styles": [
    "In Campus Class",
    "Online Live Class",
    "Online Recording (Google Classroom) Class"
  ],
  "description": "Robot က movement လုပ်နေတဲ့အချိန်တစ်ပြိုင်နက်မှာ 3D map ဖန်တီးပြီး environment ထဲမှာ ကိုယ်တိုင်ဘယ်နေရာမှာရှိတယ်ဆိုတာကို သိရှိအောင်လုပ်တဲ့စနစ်တွေဖြစ်တဲ့ (SLAM, Point Cloud Processing, 3D Mapping, Map Optimization) တို့လိုနည်းပညာတွေ လေ့လာရမယ်။ \nSensor data တွေဖြစ်တဲ့ IMU,Laser,encoder,Camera တို့ကရတဲ့ signals တွေကို filtering, transformation, frequency analysis ဘယ်လိုလုပ်ရမလဲ။ \nRobot စနစ်တွေရဲ့ stability, accuracy, speed ကို control လုပ်ဖို့အတွက် \nMathematical Control Design တွေ \nArtifical Intelligence လိုနည်းပညာတွေကို Robot perception, Decision, Control စနစ်တွေမှာ အသုံးချတတ်အောင် သင်ကြားမှာြဖစ်ပါတယ်။",
  "audience": "Robotics Diploma First Year ပီးထားတဲ့သူများ > ငယ်စဉ်ကတည်းက Electronic Hardware တွေကို စမ်းသပ်ရတာ ဝါသနာပါသူတွေ၊ \n> တကယ့် Robotics ရဲ့ Automation စနစ်အလုပ်လုပ်ပုံကို အသေးစိတ်လေ့လာလိုသူတွေ၊ \n> Robotics ဆိုင်ရာ ဘာသာရပ်တွေကို နိုင်ငံခြားမှာ သွားရောက်ပြီး ပညာသင်ဖို့ ကြိုးစားနေသူများ \n> Robot တစ်ရုပ်ကို ကိုယ်တိုင်ကိုယ်ကျ ဖန်တီးပြီး နိုင်ငံအရပ်ရပ်မှာ သေချာ Professional ကျကျ သွားရောက်လုပ်ကိုင်ချင်သူများ \n> AI & Developer နယ်ပယ်မှာ Level တစ်ခုရှိပြီးတော့ Robotics ပညာရပ်တွေကို နောက်ထပ် Skills တစ်ခုအနေနဲ့ ထပ်ဖြည့်လိုသူများ \n> နိုင်ငံတကာက ပြတဲ့ Robotics ဆိုင်ရာနည်းပညာပြပွဲတွေကို ငယ်စဉ်ကတည်းက ကြည့်ရတာ ဝါသနာပါပြီး ကိုယ်တိုင်လည်း ဒီလို နေရာမှာ ပါ၀င်ပြသခွင့်ရဖို့ စိတ်ကူးအိမ်မက်ရှိသူများ ဆိုတက်ရောက်နိုင်ပါတယ် အဓိကကတော့ နည်းပညာနယ်ပယ်ကို စိတ်၀င်စားပြီး ကိုယ်တိုင်က ဒီ‌လို အိမ်မက်တွေကိုအကောင်အထည်ဖော်ချင်တဲ့ မည်သူမဆို တက်ရောက်နိုင်ပါတယ်",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Robotics Diploma Second year"
  },
  "course_details": "ဒီ course ဟာ Robotics Diploma ရဲ့ ဒုတိယနှစ်အတွက် ဖြစ်ပြီး — \nPerception (3D SLAM), Signal Processing, Control System, နဲ့ Artificial Intelligence ကို လက်တွေ့ Robotics စနစ်ထဲမှာ အသုံးချတတ်အောင် သင်ကြားပေးဖို့ ရည်ရွယ်ပါတယ်။ \n\n-Robot sensor data ကို process & filter လုပ်တတ်မယ် \n\n-Real-time control system မျိုးစုံကို design & tune လုပ်တတ်မယ် \n\n-3D mapping, localization, path tracking တို့ကို နားလည်တတ်မယ် \n\n-AI technique မျိုးစုံ (computer vision, learning-based control) ကို robotics မှာ အသုံးပြုတတ်မယ်"
}'::jsonb),
('embedded-engineering', '{
  "slug": "embedded-engineering",
  "course_id": "004",
  "title": "Professional Embedded Engineering Diploma",
  "category": "Embedded Systems",
  "duration": "6 months",
  "summary": "Learn embedded programming with Linux, C, C++, Git, Buildroot, Yocto and STM32.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom)",
      "amount": 1500000,
      "basis": "course"
    }
  ],
  "modules": [
    "Basic – Linux + Embedded (Linux Command, Operating System ၏ အခြေခံများ)",
    "Basic – Embedded Introduction + Programming Basics + Build Tools (C Programming, Microcontroller/Microcomputer အခြေခံ)",
    "Basic – Git (Version Control ကို စနစ်တကျ အသုံးပြုခြင်း)",
    "Basic – C++ / Threading (Object-Oriented Programming, Multi-Threading )",
    "Advanced – Embedded Linux (yocto, buildroot)",
    "Advanced – Embedded Controller (STM32)"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Embedded System တွေဟာ သမားရိုးကျ ကွန်ပျူတာတွေထက် ပိုအသုံးဝင်ရတဲ့ အကြောင်းရင်းတွေကတော့ ကျစ်လျစ်သေးငယ်ပြီး စွမ်းအင်ချွေတာနိုင်ခြင်း၊ မြင့်မားသော စွမ်းဆောင်ရည်နှင့် ယုံကြည်စိတ်ချရခြင်း၊ ထုတ်လုပ်မှု စရိတ်သက်သာခြင်း စတာတွေကြောင့် လူကြိုက်များပြီး အသုံးများပါတယ်။ ဒါ့အပြင် ဒီနည်းပညာဟာ လက်ရှိ ခေတ်စားနေတဲ့ IoT (Internet of Things) ရဲ့ အဓိကသော့ချက်ဖြစ်ပါတယ်။ သင့်အိမ်က မီးသီး၊ ရေခဲသေတ္တာ၊ လုံခြုံရေးကင်မရာ အားလုံးကို အင်တာနက်နဲ့ ချိတ်ဆက်ပြီး သင့်ဖုန်းကနေ ထိန်းချုပ်နိုင်တာဟာ ဒီ Embedded System တွေကြောင့်ပါပဲ။ ဒါကြောင့် မဝေးတော့တဲ့ အနာဂတ်မှာ Smart City တွေ၊ ကိုယ်တိုင်မောင်းနှင်တဲ့ ကားများ (Autonomous Vehicles) နဲ့ AI စနစ်ပါဝင်တဲ့ စက်ရုပ်များ (Robotics) အားလုံးဟာ ဒီနည်းပညာအပေါ်မှာပဲ မူတည်ပြီး တိုးတက်လာမှာ ဖြစ်ပါတယ်။\n\nဒီ Course ဟာ သင့်ကို Embedded Software Engineering ပညာရပ်အတွက် လိုအပ်တဲ့ Skills Set တွေ အပြည့်အစုံ ပေးစွမ်းမှာ ဖြစ်ပါတယ်။ Hardware (MCU/ Board) နဲ့ Software (Linux, C++, Git) ကို တစ်ပြိုင်နက်တည်း ပေါင်းစပ်လေ့လာရတာဖြစ်တဲ့အတွက် သင်တန်းပြီးတာနဲ့-\n\nAI, Robotics, IoT နယ်ပယ်တွေမှာ Junior Level နဲ့ စတင်အလုပ်ဝင်ရောက်နိုင်မယ့် Skills တွေ။\n\nIoT Device ထုတ်လုပ်တဲ့ General Software Development Filed တွေမှာပါ ဝင်ရောက်လုပ်ကိုင်နိုင်မယ့် အခြေခံများ။\n\nController တွေ၊ Micro Computer တွေကို ပြုပြင်ဖန်တီးချင်တဲ့ Service Engineer တွေအတွက် Career Develop ဖြစ်သွားမယ့် နည်းပညာများ။\n\nစက်ရုံအလုပ်ရုံတွေမှာ Automation စက်တွေအတွက် Firmware ရေးရတဲ့၊ IoT စနစ်တွေ တပ်ဆင်ပေးရတဲ့ Embedded System Developer အဖြစ် ရပ်တည်နိုင်မယ့် လက်တွေ့ကျွမ်းကျင်မှုများ ရရှိသွားမှာဖြစ်ပါတယ်။\n\nသင်တန်းမှာ Arduino ဒါမှမဟုတ် Raspberry Pi လိုမျိုး Platform တွေနဲ့ စမ်းသပ်လေ့လာရင်း သင့်ရဲ့ ကိုယ်ပိုင် Embedded Project လေးတွေကို စတင်ဖန်တီးနိုင်ဖို့အတွက် လမ်းညွှန်ပေးသွားမှာပါ။ နောက်တစ်ကြိမ် သင်ဟာ Smart ကျတဲ့ ပစ္စည်းတစ်ခုကို သုံးလိုက်တဲ့အခါ၊ အဲဒီပစ္စည်းရဲ့ နောက်ကွယ်က နည်းပညာဦးနှောက်သေးသေးလေး ကို သင်ကိုယ်တိုင် ဖန်တီးနိုင်သူတစ်ယောက်ဖြစ်လာဖို့ ဒီသင်တန်းက မရှိမဖြစ်လိုအပ်တဲ့ ပထမဆုံး ခြေလှမ်း ဖြစ်ပါတယ်။",
  "audience": "သင့်ရဲ့ အနာဂတ် Career ရည်မှန်းချက်ဟာ အောက်ပါအချက်တွေထဲက တစ်ခုခုနဲ့ ကိုက်ညီနေတယ်ဆိုရင် ဒီ Embedded System Foundation Course ကို မဖြစ်မနေ လာရောက် Join ဖို့ အကြံပြုပါရစေခင်ဗျာ။\n\nAI, Robotics, IoT နယ်ပယ်တွေနဲ့ ဆက်စပ်တဲ့ Company တွေမှာ ဝင်ရောက်လုပ်ကိုင်ဖို့ ရည်မှန်းထားသူလား?\n\nအနာဂတ်မှာ Embedded System Engineer တစ်ယောက် ဖြစ်လာဖို့ ရည်ရွယ်ထားသူလား?\n\nRobotics Engineer Career ကို လောလောလတ်လတ် စတင်ချိန်းထားသူလား? ဒါမှမဟုတ် ချိန်းဖို့ စဉ်းစားနေသူလား?\n\nSoftware Developer ကနေ Hardware ဘက်ကိုပါ ဆက်လက်ပြီး Develop လုပ်ချင်သူလား?\n\nHardware (MCU/ Board) နဲ့ Software (Linux, C++, Git) ကို တစ်ပြိုင်နက်တည်း ပေါင်းစပ်လေ့လာပြီး ဘက်စုံကျွမ်းကျင်သူ ဖြစ်ချင်သူလား?\n\n\"သင်ကိုယ်တိုင်ရော ဒီလို Smart ကျတဲ့ ပစ္စည်းလေးတွေ ဖန်တီးဖို့ စိတ်ဝင်စားပါသလား?\" စိတ်ဝင်စားတယ်ဆိုရင် သင့်ရဲ့ နည်းပညာအနာဂတ်ကို Embedded System နဲ့ စတင်တည်ဆောက်လိုက်ပါ။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Embedded Engineering Diploma",
    "duration": "6 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "remark": "per module"
      },
      {
        "label": "ZOOM Class",
        "remark": "per month"
      }
    ]
  },
  "course_details": "Embedded System Foundation Course\" ဟာ သင့်ကို နေ့စဉ်အသုံးပြုနေရတဲ့ နည်းပညာများရဲ့ အနာဂတ်ကို ကိုယ်တိုင် ဆွဲကိုင်လှုပ်နိုင်သူ တစ်ယောက်ဖြစ်လာဖို့ စတင်မိတ်ဆက်ပေးမယ့် အခြေခံသင်တန်းတစ်ခုပါ။ Embedded System ဆိုတာ သမားရိုးကျ ကွန်ပျူတာတွေနဲ့ မတူဘဲ၊ သီးခြားလုပ်ငန်းတစ်ခု (သို့မဟုတ်) အလုပ်အနည်းငယ်ကိုပဲ တိကျ မြန်ဆန်စွာ လုပ်ဆောင်ဖို့အတွက် ဒီဇိုင်းထုတ်ထားတဲ့ နည်းပညာဦးနှောက်သေးသေးလေးတွေ ဖြစ်ပါတယ်။ ဒီစနစ်လေးတွေကို ကားများ၊ အိမ်သုံးပစ္စည်းများ၊ ကျန်းမာရေးပစ္စည်းများ၊ ဆက်သွယ်ရေးပစ္စည်းများ အပါအဝင် ဘက်ပေါင်းစုံ မှာ အများဆုံးတွေ့ရပါတယ်။"
}'::jsonb),
('robotics-developer', '{
  "slug": "robotics-developer",
  "course_id": "007",
  "title": "Robotics Developer Class",
  "category": "Robotics",
  "duration": "4 months",
  "summary": "Learn the Linux, C++ and ROS 2 skills used to develop and simulate robots.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 350000,
      "basis": "module"
    }
  ],
  "modules": [
    "Linux Foundation",
    "C++ Programming",
    "Introduction to ROS2",
    "ROS2 Intermediate (Simulation)"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "သင်တန်းရဲ့ ဒုတိယပိုင်းမှာတော့ စက်ရုပ်တည်ဆောက်ရေးအတွက် စံနှုန်းဖြစ်လာတဲ့ Robot Operating System 2 (ROS2) ကို အဓိကထားပြီး သင်ပေးမှာပါ။ Module 3 (Introduction to ROS2) မှာ ROS2 ရဲ့ အခြေခံလုပ်ဆောင်ပုံတွေ၊ Nodes, Topics, Services, Actions လိုမျိုး Communication Mechanism တွေကို နားလည်အောင် သင်ကြားပေးပြီး၊ Module 4 (ROS2 Intermediate - Simulation) မှာ သင်ယူထားတဲ့ အသိပညာတွေကို လက်တွေ့အသုံးချရမှာ ဖြစ်ပါတယ်။ ဒီ Module မှာ ROS2 ကိုသုံးပြီး စက်ရုပ်အမျိုးမျိုးရဲ့ Simulation (အတုယူ ပတ်ဝန်းကျင်) တွေ ဖန်တီးကာ စက်ရုပ်ကို ထိန်းချုပ်တာ၊ လမ်းကြောင်းရှာတာနဲ့ Sensor အချက်အလက်တွေကို ပရိုဂရမ်နဲ့ ကိုင်တွယ်တာတွေကို လက်တွေ့ကျကျ လေ့ကျင့်ရမှာပါ။ Simulation ရဲ့ အားသာချက်ကတော့ စျေးကြီးတဲ့ စက်ရုပ်အစစ်တွေမလိုဘဲ အမှားအယွင်းတွေကို လုံခြုံစွာစမ်းသပ်ပြီး လေ့ကျင့်နိုင်တာပါပဲ။ သီအိုရီ (စာတွေ့) နဲ့ လက်တွေ့လုပ်ဆောင်မှု (Hands-on) ကို ပေါင်းစပ်ပြီး ၄ လ အတွင်း အပြည့်အဝ ကျွမ်းကျင်စေဖို့ ရည်ရွယ်ပါတယ်။",
  "audience": "Robotics Developer Class က စက်ရုပ်တည်ဆောက်ရေးနယ်ပယ်မှာ အလုပ်လုပ်ချင်သူတိုင်း၊ နည်းပညာနယ်ပယ်ကို ပြောင်းချင်သူတိုင်းအတွက် အရမ်းသင့်တော်ပါတယ်။ Programming အခြေခံ မရှိသေးတဲ့သူတွေ (ဒါမှမဟုတ်) Linux ကို တစ်ခါမှ မသုံးဖူးသေးတဲ့သူတွေ ဆိုရင်လည်း အခြေခံကစပြီး သင်ပေးမှာမို့ စိတ်ပူစရာမလိုဘဲ တက်ရောက်လို့ရပါတယ်။ အထူးသဖြင့် Software Developer တွေ ဟာ သူတို့ရဲ့ C++ Programming ကျွမ်းကျင်မှုကို Robotics ရဲ့ အဆင့်မြင့်စနစ်တွေ ထိန်းချုပ်ရေးဘက်ကို ပြောင်းပြီး အသုံးချချင်တယ်ဆိုရင်၊ Mechanical/Electrical Engineer တွေ က စက်ရုပ်ရဲ့ ဒီဇိုင်းအပြင် Software ထိန်းချုပ်မှုအပိုင်းပါ တတ်မြောက်ချင်တယ်ဆိုရင်၊ ဒါမှမဟုတ် နည်းပညာအသစ်တွေကို စိတ်အားထက်သန်စွာ လေ့လာချင်တဲ့သူတွေ ဟာ ကမ္ဘာ့အဆင့်မီ ROS2 နည်းပညာနဲ့ ကိုယ်ပိုင်တီထွင်ဖန်တီးမှုတွေ လုပ်ချင်တယ်ဆိုရင် ဒီသင်တန်းဟာ မရှိမဖြစ် လေ့လာသင့်တဲ့ သင်တန်းတစ်ခု ဖြစ်ပါလိမ့်မယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Robotics Developer Class (Recording + Teacher Guided)",
    "fees": [
      {
        "label": "Module 1 Linux Foundation",
        "amount": 350000,
        "remark": "per module"
      },
      {
        "label": "Module 2 C++ Programming",
        "amount": 350000,
        "remark": "per module"
      },
      {
        "label": "Module 3 Introduction to ROS2",
        "amount": 350000,
        "remark": "per module"
      },
      {
        "label": "Module 4 ROS2 Intermediate (Simulation)",
        "amount": 350000,
        "remark": "per module"
      }
    ],
    "duration": "4 Months"
  },
  "course_details": "၄ လတာ Robotics Developer Class ဟာ ခေတ်မီစက်ရုပ်တည်ဆောက်ရေး (Robotics Development) အတွက် လိုအပ်တဲ့ နည်းပညာစံနှုန်းတွေကို အခြေခံကစပြီး အဆင့်မြင့်အထိ ပိုင်နိုင်အောင် သင်ကြားပေးမှာပါ။ သင်တန်းရဲ့ ပထမဆုံးအပိုင်းအနေနဲ့ Module 1 (Linux Foundation) မှာ စက်ရုပ်စနစ်တွေရဲ့ အခြေခံ Operating System ဖြစ်တဲ့ Linux ကို လက်တွေ့ကျကျ ကိုင်တွယ်သုံးစွဲပုံနဲ့ မရှိမဖြစ် Command တွေကို ကျွမ်းကျင်အောင် လေ့လာရပါမယ်။ ပြီးရင် Module 2 (C++ Programming) မှာ စွမ်းဆောင်ရည်မြင့်မားတဲ့ စက်ရုပ်ထိန်းချုပ်မှု ကုဒ်တွေရေးဖို့ အဓိကဘာသာရပ်ဖြစ်တဲ့ C++ ရဲ့ အခြေခံသဘောတရားတွေ၊ Data Structure တွေနဲ့ Object-Oriented Programming (OOP) ပုံစံတွေကို နက်နက်နဲနဲ သင်ကြားပေးမှာပါ။ ဒါတွေအားလုံးက အခြေခံကနေစသင်တာဆိုတော့ စိတ်ပူစရာမလိုပါဘူးနော်။ အသေးစိတ် ကျောဘက်သို့ >>"
}'::jsonb),
('robot-arm-kinematics-and-perception', '{
  "slug": "robot-arm-kinematics-and-perception",
  "course_id": "008",
  "title": "Robot Arm Kinematic and Perception Course",
  "category": "Robotics",
  "duration": "2 months",
  "summary": "Study robot arm kinematics, sensor data and motion control.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 350000,
      "basis": "course"
    }
  ],
  "modules": [
    "Kinematic",
    "Sensors",
    "Motion Control"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "သင်တန်း ပထမပိုင်းတွင် robot arm movement တွက် အ‌‌ေ ြခ ခံလိုအပ်တဲ့ Degree of Freedom (DOF) ဘယ်လိုယူဆလဲ movement တွေဘယ်လိုလုပ်လို့ရမလဲဆိုတာတွေကို တွက်ချက်ဖို့တွက် Rotation Matrix တွေ Transformation Matrices တို့ လေ့လာရမှာပါ။\nဒုတိယပိုင်းမှာတော့ robot arm တွေမှာ အသုံးများတဲ့ sensor ဖစ်တဲ့ camera အကြောင်းကို ‌‌လေ့လာရမှာဖစ်တယ်။ camera coordinate ဘယ်လိုယူဆမလဲ vision angle ကနေ robot arm motion တွက် distance ကွာခြားမှုတွေကို လေ့လာနိုင်မှာဖစ်တယ်။\nတတိယပိုင်းမှာတော့ motion ြပုလုပ်တဲ့ အဓိကအပိုင်ဖစ်တဲ့ motor ရဲ့ torque နှင့် speed ဆက်နွယ်မှုတွေ communication method တွေ control စနစ်တွေ ြဖစ်တဲ့ open-loop, feedback control, PID control လို အကြောင်းအရာများ ပါဝင်မှာြဖစ်ပါတယ်။",
  "audience": "Mechanical, Mechatronics, Electrical, Engineer တွေ , Robotics, Vision နှင့် automation ပိုင်းစိတ်ဝင်စားသူတွေ,Industrial Production/Automation line မှာအလုပ်လုပ်နေတဲ့သူတွေ လေ့လာသင့်ပါတယ်။ \nrobotics arm ကို precision & automation movement control လုပ်ချင်တဲ့သူတွေလဲ တက်ရောက်သင့်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand\nwho have gone on to work as employees in IT and engineering, including robotics companies in other\ncountries. Our students have a deep understanding of the latest tools and technologies in the field of\nAI and robotics and are equipped with the skills and knowledge they need to pursue\nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Robot Arm Kinematic and perception",
    "duration": "3 Months",
    "fees": [
      {
        "label": "Recording",
        "amount": 350000,
        "remark": "အပြီးအစီး"
      }
    ],
    "note": "Vision Guided Manipulation"
  },
  "course_details": "သင်တန်းမှာ robot arm kinematics၊ sensors data တွေ ရယူပီး robot arm ရွေ့လျားရန် ထိန်းချုပ်မှုတို့ကို နားလည်သဘောပေါက်ပြီး robot arm ကို control ြပုလုပ်ရန်တွက် လိုအပ်သော သင်္ချာအခြေခံများ၊ လက်တွေ့ကျသောပုံစံနှင့် sensor စနစ်များကို ‌လေ့လာရမှာြဖစ်တယ်။\nသီအိုရီသင်ခန်းစာများ၊ လက်တွေ့ စမ်းသပ်မှုများနှင့် အခြေခံလေ့ကျင့်ခန်းများ ပေါင်းစပ်ထားတာကြောင့် သင်တန်းသားများသည် robot arm ကို တိကျတဲ့လုပ်ဆောင်မှုတွေခိုင်းစေနိုင်ရန် နှင့် autonomous control ြပုလုပ်နိုင်ရန်တွက် လိုအပ်သောနည်းစနစ်များကို ကျွမ်းကျင်လာမှာြဖစ်တယ်။"
}'::jsonb),
('mobile-robot-design', '{
  "slug": "mobile-robot-design",
  "course_id": "009",
  "title": "Mobile Robot Design Course",
  "category": "Robotics",
  "duration": "4 months",
  "summary": "Design a mobile robot in SolidWorks and explore kinematics, simulation and ROS2.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "SolidWorks 2D,3D Design",
    "Mobile Robot Kinematics & Simulation",
    "ROS2 Overview"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "SolidWorks Software install ကစပီး 2D model တွေ 3D model တွေ အ‌‌ေ ခြခံတွေအပြင်  mobile robot တစ်ခုကိုယ်တိုင် ဆွဲနိုင်ပီး ROS model တွက်လိုအပ်တဲ့ URDF File ထုတ်နိုင်သည်ထိလေ့လာရမှာြဖစ်တယ်။\nMobile Robot Types တွေဖစ်တဲ့ (Differential,Omni,Ackermann) drive တွေအကြောင်း, robot frame coodinate, Forward Kinematics ( Wheel velocity -> Robot velocity), Inverse Kinematics (Desired Velocity -> Wheel Control), Odom and path simulation တွေပါဝင်ပီး\nROS2 Overview, Diff Drive Controller, RViz2 Visualization, Odom & TF frames publisher, Navigation စနစ်တွေထိ ထည့်သွင်းသင်ကြားပေးမှာြဖစ်ပါတယ်။",
  "audience": "- ကိုယ်တိုင် Mobile Robot တစ်ခုကို အစဆုံး design ဆွဲတည်ဆောက်ချင်တဲ့သူတွေ\n- Engineer (Mechanical, Mechatronics, Electrical)\n- Robotics Hobbyists နှင့် Robot Arm Simulation & Control ပိုင်းကို စိတ်ဝင်စားသူတွေ\n- Robotics & Automation simulation ပိုင်းစိတ်ဝင်စားသူတွေ \n- နိုင်ငံတကာက ပြတဲ့ Robotics ဆိုင်ရာနည်းပညာပြပွဲတွေကို ငယ်စဉ်ကတည်းက ကြည့်ရတာ ဝါသနာပါပြီး ကိုယ်တိုင်လည်း ဒီလို နေရာမှာ ပါ၀င်ပြသခွင့်ရဖို့ စိတ်ကူးအိပ်မက်ရှိသူများ  ဆိုတက်ရောက်နိုင်ပါတယ် အဓိကကတော့ နည်းပညာနယ်ပယ်ကို စိတ်၀င်စားပြီး ကိုယ်တိုင်က ဒီ‌လို အိမ်မက်တွေကိုအကောင်အထည်ဖော်ချင်တဲ့ မည်သူမဆို တက်ရောက်နိုင်ပါတယ်",
  "prerequisites": "Computer အခြေခံအသုံးပြုတတ်မှု\n\nSolidWorks / 3D Software အကြောင်းအနည်းငယ်သိရှိမှု (မရှိပါက သင်တန်းတွင်အဆင့်ဆင့်သင်ပေးမည်)\n\nMicrocontrollers / ROS 2 အခြေခံသိရှိမှု (မရှိပါက သင်တန်းတွင်အဆင့်ဆင့်သင်ပေးမည်)",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand\nwho have gone on to work as employees in IT and engineering, including robotics companies in other\ncountries. Our students have a deep understanding of the latest tools and technologies in the field of\nAI and robotics and are equipped with the skills and knowledge they need to pursue\nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Mobile Robot Design Course",
    "duration": "3 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 400000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "ဒီ course မှာတော့ Mobile Robot တစ်ခုကို အစအဆုံး တည်ဆောက်နိုင်ဖို့တွက် လိုအပ်တဲ့ \nDesign -> Simulation -> Control အဆင့်ဆင့်တည်ဆောက်နိုင်ဖို့ သင်ကြားပေးမဲ့ သင်တန်းြဖစ်ပါတယ်။\nသင်တန်းမှာပြီးဆုံးချိန်မှာ သင်တန်းသားတွေ အနေနဲ့  \nSolidWorks သုံးပြီး Mobile Robot ကို 3D Design & Assembly ပြုလုပ်နိုင်မယ်\nMobile Robot Kinematics (Forward, Inverse, Differential Drive Modeling) နားလည်မယ်\nROS 2 (Robot Operating System) ကို အသုံးပြုပြီး Robot Control လုပ်နိုင်မယ်"
}'::jsonb),
('robot-arm-design', '{
  "slug": "robot-arm-design",
  "course_id": "010",
  "title": "Robot Arm Design Course",
  "category": "Robotics",
  "duration": "4 months",
  "summary": "Design a robot arm in SolidWorks and study kinematics and ROS control.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "SolidWorks 2D,3D Design",
    "Robot Arm Kinematics",
    "ROS Control"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "SolidWorks Software install ကစပီး 2D model တွေ 3D model တွေ အ‌‌ေ ခြခံတွေအပြင်  robot arm တစ်ခုကိုယ်တိုင် ဆွဲနိုင်ပီး ROS model တွက်လိုအပ်တဲ့ URDF File ထုတ်နိုင်သည်ထိလေ့လာရမှာြဖစ်တယ်။\nKinematics ပိုင်းမှာတော့ arm coordinate system, Forward/Inverse Kinematics calculation, Homogeneous Transform Matrix တွေပါဝင်မှာြဖစ်တယ်။\nROS control မှာဆိုရင်တော့ simulation တွက် solidwork မှာတုန်းကထုတ်ခဲ့တဲ့ URDF File တွေကို ဘယ်လို setting ချမလဲ၊ arm joint state တွက် ြပင်ဆင်ရမှာတွေ ၊ RViz Visualization and Joint Control တွေကို လေ့လာရမှာပါ။",
  "audience": "-ကိုယ်တိုင် robot arm တစ်ခုကို အစဆုံး design ဆွဲတည်ဆောက်ချင်တဲ့သူတွေ\n- Engineer (Mechanical, Mechatronics, Electrical)\n- Robotics Hobbyists နှင့် Robot Arm Simulation & Control ပိုင်းကို စိတ်ဝင်စားသူတွေ\n- နိုင်ငံတကာက ပြတဲ့ Robotics ဆိုင်ရာနည်းပညာပြပွဲတွေကို ငယ်စဉ်ကတည်းက ကြည့်ရတာ ဝါသနာပါပြီး ကိုယ်တိုင်လည်း ဒီလို နေရာမှာ ပါ၀င်ပြသခွင့်ရဖို့ စိတ်ကူးအိပ်မက်ရှိသူများ  ဆိုတက်ရောက်နိုင်ပါတယ် အဓိကကတော့ နည်းပညာနယ်ပယ်ကို စိတ်၀င်စားပြီး ကိုယ်တိုင်က ဒီ‌လို အိမ်မက်တွေကိုအကောင်အထည်ဖော်ချင်တဲ့ မည်သူမဆို တက်ရောက်နိုင်ပါတယ်",
  "prerequisites": "အခြေခံ Computer နဲ့ 3D Software အသုံးပြုတတ်မှု                                   \nSolidWorks / Fusion 360 နဲ့ ပတ်သက်တဲ့ အခြေခံသိရှိမှု (မရှိလည်း သင်တန်းမှာသင်ပေးသည်)                                                                   \nMicrocontrollers/ ROS နဲ့ သက်ဆိုင်ရာအခြေခံနားလည်မှု D34(မရှိလည်း သင်တန်းမှာသင်ပေးသည်)",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand\nwho have gone on to work as employees in IT and engineering, including robotics companies in other\ncountries. Our students have a deep understanding of the latest tools and technologies in the field of\nAI and robotics and are equipped with the skills and knowledge they need to pursue\nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Robot Arm Design Course",
    "duration": "3 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 400000,
        "remark": "အပြီးအစီး"
      }
    ],
    "note": "(Solidwork, Kinematic, ROS)"
  },
  "course_details": "ဒီ course မှာတော့ Robot Arm တစ်ခုကို အစအဆုံး တည်ဆောက်နိုင်ဖို့တွက် လိုအပ်တဲ့ \nDesign -> Simulation -> Control အဆင့်ဆင့်လေ့လာရမဲ့ သင်တန်းဖစ်ပါတယ်။\nသင်တန်းမှာပါဝင်မှာတွေကတော့ \n- Solidworks 2D,3D model design (arm joint, link, base frame)\n- Arm Kinematics (Forward/Inverse Kinematics Simulation)\n-ROS Controller (ros control, URDF/Xacro file format)"
}'::jsonb),
('ros2-robotics-programming', '{
  "slug": "ros2-robotics-programming",
  "course_id": "011",
  "title": "ROS2 Robotics Programming Framework",
  "category": "Robotics",
  "duration": "2 months",
  "summary": "Learn the architecture and communication concepts of the ROS2 framework.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 400000,
      "basis": "course"
    }
  ],
  "modules": [
    "Robot Operating System Framework"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "ROS & ROS2 ဆိုတာဘာလဲ ဘယ်လိုနေရာတွေမှာအသုံးချတာလဲ ဘာတွက်အသုံးြပုရမှာလဲ။\nROS2 Architecture and concept\nROS2 Command\nC/C++ နဲ့ node တစ်ခု တည်ဆောက်နည်း\ntopic, service, parameter တည်ဆောက်နည်း\nLaunch File တွေဘယ်လိုဖန်တီးမလဲ\nURDF file တွေဘယ်လိုဖန်တီးမလဲ\nRViz မှာ model တွေ ဘယ်လိုထည့်လို့ရမလဲ။\nTF2 အကြောင်းနဲ့ Differential Drive Control စတဲ့နည်းစနစ်တွေကို သင်ကြားမှာဖစ်ပါတယ်။",
  "audience": "- Engineering Students တွေ\n- Robotics ကို စတင်လေ့လာချင်သူတွေ \n- ROS2 ကိုလေ့လာဖို့ပြင်နေတဲ့သူတွေ \n- Industrial Robot တွေရဲ့ architecture တွေကို လေ့လာချင်တဲ့သူတွေ တက်ရောက်သင့်တဲ့အတန်းတစ်ခုြဖစ်ပါတယ်။",
  "prerequisites": "- Computer နဲ့ Programming အခြေခံ",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand\nwho have gone on to work as employees in IT and engineering, including robotics companies in other\ncountries. Our students have a deep understanding of the latest tools and technologies in the field of\nAI and robotics and are equipped with the skills and knowledge they need to pursue\nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "ROS2 Robotics Programming Framework",
    "duration": "2 Months",
    "fees": [
      {
        "amount": 400000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "ဒီ course ရည်ရွယ်ချက်ကတော့ Robot Operating System2 (ROS2) အခြေခံကို ကျွမ်းကျင်ပိုင်နိုင်ဖို့တွက်ဖစ်တဲ့တွက် \nROS2 နဲ့ robot system တစ်ခု ဘယ်လိုတည်ဆောက်မလဲ။\nros2 မှာအသုံးပြုထားတဲ့ node,topic,service communication နည်းလမ်းတွေ \nGazebo simulation & RViz2 visualization လို software တွေမှာ simulate လုပ်တဲ့နည်းတွေ ကို သင်ကြားပေးမှာဖစ်တယ်။"
}'::jsonb),
('embedded-linux', '{
  "slug": "embedded-linux",
  "course_id": "012",
  "title": "Embedded Application Processor - Linux Master Class",
  "category": "Embedded Systems",
  "duration": "2 months",
  "summary": "Build embedded Linux systems using traditional tools, Buildroot and Yocto.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "Linux For Embedded System",
    "Embedded Introduction",
    "C, C++ Programming Basic & Build Tools",
    "Version Control System",
    "Build Linux System For Embedded Micro Processor (Traditional Way)",
    "Build Linux System For Embedded Micro Processor (Buildroot)",
    "Build Linux System For Embedded Micro Processor (Yocto Framework)"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Embedded Linux စနစ်တွေကို အခြေခံကနေစပြီး စနစ်တကျ တည်ဆောက်နိုင်သူတစ်ယောက်ဖြစ်အောင် လေ့ကျင့်ပေးမှာပါ။ သင်တန်းတစ်ခုလုံးကို Module ၇ ခု ခွဲခြားထားပြီး၊ သီအိုရီ (စာတွေ့) ရော လက်တွေ့ (Hands-on) ပါ ညီမျှစွာ ပေါင်းစပ်သင်ကြားပေးမှာပါ။\n\nModule 01 - Linux For Embedded System: Embedded စနစ်တွေရဲ့ အသက်သွေးကြောဖြစ်တဲ့ Linux OS ကို ကျွမ်းကျင်စွာ ကိုင်တွယ်ဖို့နဲ့ System Level မှာ လုပ်ဆောင်ဖို့ လိုအပ်တဲ့ နက်နဲတဲ့ Linux Command တွေကို လေ့လာရပါမယ်။\n\nModule 02 - Embedded Introduction: Embedded System ရဲ့ သဘောတရားတွေ၊ ဖွဲ့စည်းပုံတွေနဲ့ Hardware-Software ပေါင်းစပ်ပုံတွေကို နားလည်အောင် ရှင်းပြပေးမှာပါ။\n\nModule 03 - C, C++ Programming Basic & Build Tools: Embedded နယ်ပယ်ရဲ့ မရှိမဖြစ် ဘာသာရပ်ဖြစ်တဲ့ C/C++ Programming ကို အခြေခံကနေစပြီး System ကုဒ်တွေရေးသားရာမှာ လိုအပ်တဲ့ Build Tools တွေကိုလည်း တစ်ပါတည်း လေ့လာရပါမယ်။\n\nModule 04 - Version Control System: Project ကြီးတွေမှာ အရေးပါတဲ့ ကုဒ်ထိန်းသိမ်းမှုစနစ်ဖြစ်တဲ့ Git လိုမျိုး Version Control System တွေကို ပရော်ဖက်ရှင်နယ်ဆန်ဆန် အသုံးပြုပုံကို လေ့ကျင့်ရပါမယ်။\n\nဒုတိယပိုင်း- Embedded Linux System တည်ဆောက်ခြင်း\nModule 05 - Build Linux System For Embedded Micro Processor (Traditional Way): Embedded ပရိုဆက်ဆာတွေအတွက် Linux System ကို အစအဆုံး ကိုယ်တိုင် ဘယ်လို Compile လုပ်ရမယ်ဆိုတာကို Traditional (သမားရိုးကျ) နည်းလမ်း အတိုင်း စနစ်တကျ လေ့လာရပါမယ်။\n\nModule 06 & 07 - Build Linux System For Embedded Micro Processor (Buildroot & Yocto Framework): ခေတ်မီစက်မှုလုပ်ငန်းသုံး စနစ်များ (Industrial Systems) အတွက် Linux Image တွေကို Buildroot နဲ့ Yocto Framework လိုမျိုး နည်းပညာတွေသုံးပြီး စနစ်တကျ၊ အလွယ်တကူ တည်ဆောက်ပုံကို Master အဆင့်အထိ လေ့ကျင့်ရပါမယ်။\n\nဒီသင်တန်းပြီးသွားရင် သင်ဟာ ကားတွေ (Automotive)၊ IoT Device တွေ (Smart Home/City) နဲ့ စက်မှုစက်ရုပ်တွေ ရဲ့ ထိန်းချုပ်ရေးစနစ်တွေ (Control Systems) ကို ကိုယ်တိုင်ဖန်တီး၊ ပြင်ဆင်နိုင်သူတစ်ယောက် ဖြစ်လာမှာပါ။",
  "audience": "Software Developer များ: လက်ရှိ Software Development လုပ်နေပြီး Hardware နဲ့ Software ကို တစ်ပြိုင်နက်တည်း အပြိုင်လေ့လာချင်သူ၊ Linux Kernel Level အထိ ဆင်းပြီး Develop လုပ်လိုသူများ။\n\nElectronics/Computer Engineer များ: Hardware ပိုင်းကို နားလည်ပြီး Linux ကိုသုံးပြီး ပရိုဆက်ဆာဘုတ်တွေပေါ်မှာ ကိုယ်ပိုင် OS ကို တည်ဆောက်ချင်သူများ။\n\nRobotics Engineer အသစ်များ: Robotics Career ကို စတင်နေသူများ (သို့မဟုတ်) ပြောင်းလဲလိုသူများအတွက် ROS (Robot Operating System) ရဲ့ အခြေခံ OS ဖြစ်တဲ့ Linux System ကို နက်နဲစွာ နားလည်ထားဖို့ မဖြစ်မနေ လိုအပ်သူများ။\n\nIoT Developer များ: IoT Device တွေရဲ့ Firmware နဲ့ Operating System ကို ကိုယ်တိုင်ဖန်တီးနိုင်တဲ့ အဆင့်မြင့် Skills တွေ လိုချင်သူများ။\n\nအခြေခံရှိပြီးသူများ: C/C++ နဲ့ Linux Basic အနည်းငယ်ရှိပြီး Yocto Framework လိုမျိုး ခေတ်မီ Tool တွေကို အသုံးပြုကာ Embedded Linux Master ဖြစ်ချင်သူများ။\n\nဒီ Program ဟာ သင့်ကို စက်မှုလုပ်ငန်းသုံးစနစ်တွေမှာ Firmware ရေးရတဲ့၊ IoT စနစ်တွေ တပ်ဆင်ပေးရတဲ့ Embedded System Developer အဖြစ် ရပ်တည်နိုင်အောင် ပြင်ဆင်ပေးမှာဖြစ်လို့၊ ဒီနယ်ပယ်ကို စိတ်ဝင်စားသူတိုင်း မဖြစ်မနေ လာရောက် Join ဖို့ အကြံပြုပါတယ်! စမတ်ကျတဲ့ နည်းပညာခေတ်ရဲ့ ဖန်တီးရှင် ဖြစ်ဖို့ အခုပဲ စတင်လိုက်ပါ။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "012 Embedded Linux Course",
    "duration": "2 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 500000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "Embedded Linux ဟာ ကျွန်တော်တို့ရဲ့ နေ့စဉ်ဘဝကို ပြောင်းလဲပေးနေတဲ့ နည်းပညာတွေရဲ့ အဓိကကျောထောက်နောက်ခံပါ။\nဒီပညာရပ်တွေဟာ အောက်ပါနယ်ပယ်တွေမှာ လက်တွေ့ဘဝနဲ့ ထိတွေ့နေပါတယ်-\n\nကားများ (Automotive): 🚗\n\nကားတွေရဲ့ Infotainment System (Music, Navigation) တွေ၊ Digital Dashboard တွေနဲ့ Driver Assistance System (ADAS) တွေရဲ့ နောက်ကွယ်မှာ Embedded Linux က အဓိကလည်ပတ်နေပါတယ်။\n\nIoT (Internet of Things) နှင့် Smart Home: 🏡\n\nSmart Refrigerator တွေ၊ လုံခြုံရေးကင်မရာတွေ၊ Smart Router တွေနဲ့ အိမ်သုံး စက်ရုပ်ဖုန်စုပ်စက် (Robot Vacuum) တွေဟာ Linux ကို အခြေခံထားတဲ့ Embedded System တွေပါပဲ။ သင့်ရဲ့ Device တွေကို Internet နဲ့ ချိတ်ဆက်ထိန်းချုပ်နိုင်တာ ဒီနည်းပညာကြောင့်ပါ။\n\nစက်မှုလုပ်ငန်းသုံး စက်ရုပ်များ (Industrial Robotics): 🤖\n\nစက်ရုံအလုပ်ရုံတွေက Automation စနစ်တွေ၊ CNC Machines တွေနဲ့ ထုတ်လုပ်မှုထိန်းချုပ်ရေးစနစ်တွေ (Industrial Control Systems) ဟာ Linux ရဲ့ မြင့်မားတဲ့ စွမ်းဆောင်ရည်နဲ့ ယုံကြည်စိတ်ချရမှု (Reliability) ကို အသုံးပြုထားတာ ဖြစ်ပါတယ်။\n\nဒီသင်တန်းကနေ ရရှိမယ့် Skill Set တွေက သင့်ကို AI, Robotics နဲ့ IoT နယ်ပယ်တွေမှာ တကယ့် Real-life Project တွေ ကို ကိုင်တွယ်နိုင်တဲ့ Junior/Mid-level Engineer တစ်ယောက်အဖြစ် တွန်းပို့ပေးမှာပါ။"
}'::jsonb),
('embedded-controller-stm32', '{
  "slug": "embedded-controller-stm32",
  "course_id": "013",
  "title": "Embedded Controller Class ( STM32 )",
  "category": "Embedded Systems",
  "duration": "2 months",
  "summary": "Program STM32 controllers, interface with sensors and integrate a real-time operating system.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "STM32 Introduction & Development Environment Setup",
    "GPIO, Timer, Interrupt, ADC",
    "UART, I2C, SPI Communication",
    "Sensor & Peripheral Interface (LCD, Motor, etc.)",
    "RTOS အခြေခံနဲ့ Project Integration",
    "Final Project: Real-world Embedded System Design"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "IoT Device တွေ၊ Smart Home Control System, Industrial Automation, Medical Device, Robotics, Drone Control, Automotive Embedded System လို နယ်ပယ်တွေမှာ အမြဲတမ်းအသုံးချနိုင်တဲ့အထိ လေ့လာရမှာဖြစ်ပါတယ်။ Engineering Students, Technicians, Hobbyists, Makers နဲ့ IoT/Robotics နယ်ပယ် စတင်ချင်သူတိုင်း တက်ရောက်သင့်ပါတယ်။ ဒီအတန်းလေးရဲ့ အားသာချက်ကတော့ Industrial Level Embedded Project တွေကို တည်ဆောက်လာနိုင်မယ်၊ IoT/Automation/Robotics နယ်ပယ်တွေမှာ လက်တွေ့အသုံးချနိုင်လာမယ်။ ဒါ့အပြင် Coding, Hardware Interface နဲ့ Embedded System Design ပိုင်းတွေကို လက်တွေ့ကျကျပိုမြင်လာပြီး Career Path ကို တိုးချဲ့နိုင်မယ့် အကျိုးကျေးဇူးများ ရရှိတွေရရှိလာမှာဖြစ်ပါတယ်။",
  "audience": "Engineering Students / Graduates – Electronics, Mechatronics, Computer Engineering စသည့် ဘာသာရပ်တွေကို စတင်သင်ယူနေသူများ\n\nArduino, Raspberry Pi တို့ကို လေ့လာပြီး STM32 နဲ့ Professional Embedded Development ကို စတင်ချင်သူများ\n\nEmbedded System အခြေခံ သိချင်သူ, IoT Project ကို စတင်ချင်သူများ\nTechnicians & Developers – IoT Device, Automation System, Robotics, Drones, Smart Home Project လို လက်တွေ့ Project လုပ်ချင်သူများ\n\nArduino မှ STM32 ကို အဆင့်မြှင့်ပြီး Peripheral Control, RTOS, Sensor Interface တို့ကို လေ့လာချင်သူများ\n\nEmbedded Development Career ကို တိုးချဲ့ချင်သူများ\nIndustrial Automation, Automotive Electronics, Medical Device, Consumer Electronics နယ်ပယ်တွေမှာ တိုက်ရိုက်အသုံးချနေသူများ\n\nFirmware Developer, Hardware Engineer တို့လို အလုပ်အတွေ့အကြုံရှိပြီး STM32 နဲ့ အထူးကျွမ်းကျင်မှုပိုတိုးချင်သူများ\n\nResearcher & Innovator များ – Real-life Project, Industrial Product Design တွေကို တိုက်ရိုက်တည်ဆောက်ချင်သူများ",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Embedded Controller Course ( STM32 )",
    "duration": "2 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 500000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "သင်သိထားတဲ့ Arduino က hobby အဆင့်မှာ ကျန်ခဲ့ပါပြီ။ ဒီသင်တန်းကို Recording Video Lessons + Teacher Guided ပုံစံနဲ့ လေ့လာရမှာဖြစ်ပြီး သင်ခန်းစာတိုင်းမှာ ၊ Coding Example တွေ၊ Hands-on Lab တွေနဲ့ Project-based လေ့ကျင့်ခန်းတွေပါဝင်ပါ မယ်။ Industrial Grade STM32 Microcontroller အခြေခံ၊ Peripheral Control (GPIO, Timer, UART, I2C, SPI, ADC)၊ Sensor & Module Interface, RTOS အခြေခံအသုံးချနည်းများ စသည်တို့ကို တစ်ဆင့်ချင်းလေ့လာရမှာဖြစ်ပြီး C Programming နဲ့ Electronics အခြေခံများသိထားရမှာဖြစ်ပါတယ်။"
}'::jsonb),
('cpp-for-ai-and-robotics', '{
  "slug": "cpp-for-ai-and-robotics",
  "course_id": "014",
  "title": "C++ for AI and Robotics Engineering",
  "category": "Programming",
  "duration": "2 months",
  "summary": "Learn C and C++ programming, memory management, algorithms and multithreading for AI and robotics.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 350000,
      "basis": "course"
    }
  ],
  "modules": [
    "C Programming Basics: Installation, Hello World, Standard I/O, Variables, Operators, Conditionals, Loops, Functions, Recursion",
    "Advanced C Concepts: Random, Enum, Scope & Lifetime, Storage Classes, Arrays, Char Arrays, String Handling",
    "Number System Conversions: Binary, Decimal, Hexadecimal, Octal conversions",
    "Pointers & Memory: Pointer Basics, Pointer Arithmetic, Arrays & Pointers, Pass by Reference, Function Returning Pointer, Endianness",
    "Structures & Dynamic Memory: Structures, Structure Pointers, Dynamic Memory Allocation, Dynamic Arrays",
    "File Handling: File Modes, Writing (putc, fputs, fprintf), Reading (getc, fgets, fscanf), EOF",
    "C++ Basics: Variables, Constants, I/O (cin, cout), Operators, Data Types, First Programs",
    "Object-Oriented Programming: Classes, Objects, Member Functions, Access Specifiers, Constructors, Encapsulation",
    "STL & Data Structures: Vectors, Linked Lists, Doubly Linked Lists, STL Containers & Algorithms",
    "Searching & Sorting: Linear Search, Binary Search, Jump Search, Bubble Sort, Insertion Sort, Selection Sort",
    "Advanced C++ Concepts: Function Overloading, Generic Programming (Templates), Streams, OOP Design Principles",
    "Multithreading & Real-Life Applications: Threading, Concurrency, AI & Robotics Projects, Optimization, Sensor & Motion Control"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "C++ Programming က Programming Language တွေအားလုံးနီးပါးရဲ့ ဖခင်လို့ပြောလို့ရပါတယ်၊ ဒီ programming ကိုရထားရင်ကျွန်တော်တို့ ရဲ့ AI, Robotics Field မှာတင်မဟုတ်ပဲ၊ Multimedia Software, Financial Software, QT GUI Software တွေကိုပါ ရေးနိုင်သွားမှာဖြစ်ပြီး၊ မတူညီတဲ့ hardware platforms မျိုးစုံပေါ်မှာ တပ်ဆင်အသုံးပြုလို့ရမယ့် ဆော့ဝဲလ်တွေကိုပါ ဖန်တီးနိုင်သွားမှာဖြစ်ပါတယ်။",
  "audience": "Engineering Students, AI Enthusiasts, Robotics Researchers, Technicians, Hobbyists, Makers တွေကို အထူးသင့်တော်ပြီး AI & Robotics Project တွေကို Professional Level နဲ့ တည်ဆောက်ချင်သူတိုင်း တက်ရောက်သင့်ပါတယ်။ High-performance C++ Programming Skill ကို လက်တွေ့ကျကျ တိုးတက်လာစေပြီး AI/Robotics အတွက် Optimization နဲ့ Real-time System Design ကို နားလည်နိုင်မယ်။ Industrial Level Robotics & AI Application တွေကို တည်ဆောက်နိုင်မယ့် အခြေခံတစ်ခုဖြစ်ပြီး Career Path ကို တိုးချဲ့နိုင်မယ့် အကျိုးကျေးဇူးတွေ ရရှိလာမှာဖြစ်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "C++ for AI and Robotics Engineering",
    "duration": "2 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 350000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "C++ Programming Language ကို AI နဲ့ Robotics Engineering မှာ တိုက်ရိုက်အသုံးချနိုင်အောင် လေ့လာကြရမှာဖြစ်ပါတယ်။ အခြေခံ Syntax မှ စပြီး Object-Oriented Programming, Data Structures, Algorithm Optimization, Multithreading, Real-time Control,  Memory Managements တွေအထိပါလေ့လာမှာဖြစ်ပါတယ်။။ ထို့အပြင် C++ Libraries တွေကို ဘယ်လိုအသုံးပြုရမလဲနဲ့ Library တွေကို ဖန်တီးနိုင်တဲ့အထိ ပါ လေ့လာကြရမှာဖြစ်ပါတယ်။ C++ Programming က Programming Language တွေအားလုံးနီးပါးရဲ့ ဖခင်လို့ပြောလို့ရပါတယ်၊"
}'::jsonb),
('linux-system-administration', '{
  "slug": "linux-system-administration",
  "course_id": "015",
  "title": "Linux System Administrator Class",
  "category": "Linux",
  "duration": "2 months",
  "summary": "Manage Linux users, services, storage, networking, security and backups.",
  "fees": [
    {
      "mode": "Recording + Teacher Guided",
      "amount": 350000,
      "basis": "course"
    },
    {
      "mode": "ZOOM Class",
      "amount": 600000,
      "basis": "course"
    },
    {
      "mode": "In-Campus",
      "amount": 800000,
      "basis": "course"
    }
  ],
  "modules": [
    "Introduction to Linux & RHEL7 – Overview, Installation, File System Navigation, Basic Commands, File Permissions",
    "Users & Groups – Creating & Managing Users, Groups, Password Policies, sudo Privileges",
    "Shell & Command Line Essentials – Bash Shell, Shell Scripting, Environment Variables, Aliases, Text Processing",
    "Package Management – YUM, RPM, Software Installation, Updates, Repositories, Dependency Resolution",
    "Process & Service Management – Systemd, Daemon Control, Process Monitoring, Scheduling Jobs (cron/at)",
    "Storage & File System Administration – Partitioning, Formatting, Mounting, LVM, Disk Quotas",
    "Networking Basics – IP Configuration, Network Tools, SSH, Remote Access, DNS & Routing",
    "Security & Firewall – SELinux, firewalld, iptables, Secure Communication, Hardening Techniques",
    "Monitoring & Performance – CPU, Memory, Disk, Network Monitoring, Log Management, Troubleshooting",
    "Automation & Scripting – Bash Scripts, Cron Jobs, Routine Task Automation, Backup & Restore",
    "Real-Life Applications & Projects – Web Servers, Database Servers, Network Services, Enterprise Linux Environment"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Enterprise Linux Environment ကို တိုက်ရိုက် စီမံနိုင်မယ်, Server Configuration, Automation, Backup/Restore, Security Hardening စတာတွေကိုလည်း စနစ်တကျလုပ်တက်လာမယ်။ ထို့အပြင် System Administration, Cloud, DevOps နယ်ပယ်များမှာ အသုံးပြုရမယ့် Techanical Skills နဲ့ system design & architecture တွေကိုလည်း သေချာနားလည်သွားမှာဖြစ်ပါတယ်။",
  "audience": "Computer အခြေခံရှိရုံနဲ့ တက်ရောက်နိုင်ပြီး၊ IT Students, System Administrators, DevOps Engineers, Network Engineers, Security Professionals, Hobbyists, Linux Enthusiasts တို့အတွက် အထူးသင့်တော်တဲ့အပြင် Enterprise Linux Server, Web Server, Database Server, Cloud, Virtualization & Containerization Platforms တွေကို လက်တွေ့အသုံးချနိုင်ချင်သူတိုင်း တက်ရောက်သင့်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Linux for System Administration",
    "duration": "2 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 350000,
        "remark": "အပြီးအစီး"
      },
      {
        "label": "ZOOM Class",
        "amount": 600000,
        "remark": "အပြီးအစီး"
      },
      {
        "label": "In-Campus",
        "amount": 800000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "Enterprise Server, Cloud Computing, Networking, DevOps, Cybersecurity, Database Management, Embedded Systemsစတဲ့ နယ်ပယ်များတွင် အဓိကအသုံးပြုကြ တဲ့ Linux Operating System ကို Red Hat Infrastructure Course အခြေခံထားပြီးလေ့လာရမှာဖြစ်ပါတယ်။ Open Source, Stable, Secure, Low-resource OS ဖြစ်တာကြောင့် Enterprise Environment တွေမှာ Windows ထက် ပိုမိုကျယ်ကျယ်ဝန်းဝန်း အသုံးပြုနေကြပါတယ်။"
}'::jsonb),
('linux-for-ai-and-robotics', '{
  "slug": "linux-for-ai-and-robotics",
  "course_id": "016",
  "title": "Linux For AI , Robotics Engineering",
  "category": "Linux",
  "duration": "1.5 months",
  "summary": "Learn the Linux commands, permissions, packages and services used in AI and robotics.",
  "fees": [
    {
      "mode": "Recording + Teacher Guided",
      "amount": 350000,
      "basis": "course"
    },
    {
      "mode": "ZOOM Class",
      "amount": 500000,
      "basis": "course"
    },
    {
      "mode": "In-Campus",
      "amount": 700000,
      "basis": "course"
    }
  ],
  "modules": [
    "Introduction to Linux & RHEL7 – Overview, Installation, File System Navigation, Basic Commands, File Permissions",
    "Users & Groups – Creating & Managing Users, Groups, Password Policies, sudo Privileges",
    "Shell & Command Line Essentials – Bash Shell, Shell Scripting, Environment Variables, Aliases, Text Processing",
    "Package Management – YUM, RPM, Software Installation, Updates, Repositories, Dependency Resolution",
    "Process & Service Management – Systemd, Daemon Control, Process Monitoring, Scheduling Jobs (cron/at)"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Enterprise Robotics, AI Systems, Industrial Automation, Embedded Systems တို့မှာ အသုံးပြုတဲ့ Linux System ကို လေ့လာပြီးပြီဆိုရင်တော့ Robotic, AI Career ကို စတင်လို့ရမယ့် အခြေခံ သင်တန်းလေးတစ်ခုပဲဖြစ်ပါတယ်။ Linux Environment ကို တိုက်ရိုက် စီမံနိုင်မယ်, Robotics Control Server Configuration, Automation, Backup/Restore, Security Hardening စတာတွေကိုလည်း စနစ်တကျလုပ်တက်လာမယ်။ ထို့အပြင် Robotics Software/Hardware Automation Pipeline, Containerization , Cloud, DevOps နယ်ပယ်များမှာ အသုံးပြုရမယ့် Techanical Skills နဲ့ system design & architecture တွေကိုလည်း သေချာနားလည်သွားမှာဖြစ်ပါတယ်။",
  "audience": "Computer အခြေခံရှိရုံနဲ့ တက်ရောက်နိုင်ပြီး၊ Robotics Engineer, AI Engineer Field ထဲကို မဝင်ရောက်ခင်၊ ဝင်ရောက်ချင်သူတွေအတွက် အခြေခံစတင်လေ့လာရမယ့် အတန်း တစ်ခုဖြစ်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Linux For AI , Robotics Engineering",
    "duration": "1 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 350000,
        "remark": "အပြီးအစီး"
      },
      {
        "label": "ZOOM Class",
        "amount": 500000,
        "remark": "အပြီးအစီး"
      },
      {
        "label": "In-Campus",
        "amount": 700000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "AI နဲ့ Robotics Field တွေမှာ Linux Knowledge က အဓိကကျတဲ့ အရင်းအမြစ်တစ်ခုပါ။ ဒီသင်တန်းမှာ သင်တွေ့မြင်ရမယ့် Ubuntu Linux ကို Installation, File System, Basic Commands, User & Group Management, Shell Scripting, Package Management, Networking, Security, Process & Service Management စတာတွေကို လက်တွေ့ကျကျ သင်ယူနိုင်မယ်။ အခြေခံစနစ်မှစပြီး Automation, Monitoring, Virtualization, Containers, Backup & Restore အထိ လေ့လာရမှာဖြစ်ပြီး AI & Robotics Project တွေမှာ တိုက်ရိုက်အသုံးချနိုင်မှာပဲဖြစ်ပါတယ်."
}'::jsonb),
('real-time-operating-systems', '{
  "slug": "real-time-operating-systems",
  "course_id": "017",
  "title": "Realtime Operation Master Class",
  "category": "Embedded Systems",
  "duration": "4 months",
  "summary": "Study FreeRTOS scheduling and task coordination on an emulator and STM32 hardware.",
  "fees": [
    {
      "mode": "Recording + Teacher Guided ( Basic + advanced )",
      "amount": 1000000,
      "basis": "course"
    }
  ],
  "modules": [
    "Basic – Real-Time Operating Systems with FreeRTOS (Emulator-Based)",
    "Advanced – Real-Time Operating Systems with FreeRTOS (STM32 Micro Controller Processor)"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "FreeRTOS အခြေခံအကြောင်းအရာများ၊ Task, Scheduling, Queue, Semaphore စသည်တို့ကို Emulator ပေါ်တွင် hardware မလိုဘဲ လေ့လာနိုင်ပြီး, Advanced အဆင့်တွင် STM32 Microcontroller ကို အသုံးပြုပြီး Real Hardware အပေါ်မှာ လက်တွေ့ Project တည်ဆောက်သွားပြီးလေ့လာကြရမှာဖြစ်ပါတယ်။ သင်တန်းတက်ရန်အတွက် အခြေခံလိုအပ်ချက်မှာ Programming (C Language အခြေခံ), Computer နဲ့ Technical Knowledge အနည်းငယ် ရှိပြီး Laptop တစ်လုံးရှိပါက စတင်နိုင်ပါသည်။ \n\nRTOS ကို အသုံးပြုနေသော နေရာများ\nEmbedded Systems\nIoT device, Smart home appliances\nWearable devices (Smartwatch, Fitness trackers)\nIndustrial Automation\nPLCs (Programmable Logic Controllers),\nRobotics & Factory Control Systems,\nAutomotive Systems,\nEngine Control Units (ECU),\nAdvanced Driver Assistance Systems (ADAS),\nAutonomous Driving Systems,\nTelecommunication & Networking,\nRouters, Switches, Modems,\n5G & IoT Edge Devices,\nAerospace & Defense,\nFlight control systems (avionics),\nDrones, UAV control,\nRadar & communication systems,\nMedical Devices,\nPatient Monitoring Systems,\nMRI, CT Scanners,\nLife-critical devices (Pacemakers, Ventilators),",
  "audience": "ဒီသင်တန်းကို Programming နဲ့ Embedded Systems ကို စတင်ချင်သူများ၊ Computer/IT/Engineering Students, IoT & Robotics စိတ်ဝင်စားသူများ၊ Software Developer မှ Hardware/Embedded လောကသို့ Career Transition လုပ်ချင်သူများနဲ့ အချိန်နှင့်တစ်ပြေးညီ စက်ပစ္စည်းများကို ထိန်းချုပ်ကိုင်တွယ်ဖန်တီးချင်သူတွေ အတွက် ပိုသင့်တော်တဲ့သင်တန်းတစ်ခုဖြစ်ပါတယ်။ Beginner to Advanced အဆင့်အလိုက် လေ့လာရမှာဖြစ်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Realtime Operationg System ( Online Live )",
    "duration": "2 Months",
    "fees": [
      {
        "label": "Level 1 - for CS",
        "amount": 500000
      },
      {
        "label": "Level 2- for Engineer ARM Pheripherial",
        "amount": 500000
      }
    ]
  },
  "course_details": "RTOS က time-critical, reliable, predictable response လိုအပ်တဲ့ systems တွေအတွက် အဓိကအသုံးဝင်ပြီး, embedded systems, automotive, robotics, IoT, medical, aerospace လို နယ်ပယ်တွေမှာ အကျယ်ကြီး အသုံးပြုနေကြပါတယ်။",
  "advanced_prerequisite": "Required STM32 Embedded Programming"
}'::jsonb),
('open-source-developer', '{
  "slug": "open-source-developer",
  "course_id": "018",
  "title": "Practical Open Source Developer Class",
  "category": "Programming",
  "duration": "1 month",
  "summary": "Contribute to open source projects using version control, Docker, pull requests and CI/CD.",
  "fees": [
    {
      "mode": "Recording + Teacher Guided",
      "amount": 350000,
      "basis": "course"
    }
  ],
  "modules": [
    "Pull Request Lifecycle",
    "Licensing Basics",
    "Version Control System ( project management )",
    "Advanced Docker and Development Environment",
    "Build System (Jenkins, Github Actions)",
    "Continuous Integration/Continuous Deployment (CI/CD):"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "ကိုယ့်ရဲ့ ကိုယ်ပိုင် Project ဒါမှမဟုတ် ကိုယ်တိုင် ပါဝင် develop လုပ်ပေးနေရတဲ့ Projects များတွင် Open Source Project Contributor အဖြစ် လုပ်ကိုင်နိုင်ဖို့အတွက် ၊ Professional Developer Workflow, CI/CD Automation, Licensing Knowledge စတဲ့ အပိုင်းတွေကို တစ်လ တည်းနဲ့ ကျွမ်းကျင်သွားအောင် လေ့လာကြရမှာဖြစ်ပါတယ်။ အထူးသဖြင့် Git/GitHub workflow, Docker-based development environment, Jenkins/Github Actions build systems တို့ကို Practical ရော လက်တွေ့ သဘောတရားတွေကိုပါ ပေါင်းပြီး လေ့လာရမှာဖြစ်တဲ့အတွက်  Team Collaboration, Real-World Project Development တွင် အသုံးချနိုင်မှာဖြစ်ပါတယ်။ သင်တန်းပြီးဆုံးပြီးသွားရင် အရင်က တစ်ယောက်တည်းပဲလုပ်တက်တဲ့ developer မဟုတ်တော့ပဲ ၊ Community နဲ့ဆောင်ရွက်တက်သော၊ Open Source Community အတွက် တကယ့်အကျိုးပြုပေးနိုင်သော Contributor တစ်ဦးအဖြစ်ရပ်တည်နိုင်မှာဖြစ်ပါတယ်။",
  "audience": "ဒီသင်တန်းကို Software Developers, Computer Science Students, DevOps Engineers, Open Source Contributor လုပ်ချင်သူများ, Team Collaboration & Project Management ကို ပိုမိုကျွမ်းကျင်ချင်သူများ အတွက် သင့်လျော်ပါတယ်။\n ဒီလို Open Source Contribution လုပ်ဆောင်မှုတွေကနေ ရရှိနိုင်တဲ့ income model တွေကလည်း အလွန်ကျယ်ပြန့်လာပြီး၊ ကမ္ဘာ့ IT company ကြီးတွေက လစာမြင့်မားတဲ့ Senior DevOps/Engineer ရာထူးတွေ ($2000-$8000+) အတွက်ခေါ်ယူတာ၊ GitHub Sponsors လို platform တွေကနေ တိုက်ရိုက်ထောက်ပံ့တာ၊ Upwork/Toptal တို့မှာ DevOps, CI/CD, Docker skill တွေနဲ့ high paying freelance project တွေ (တစ်နာရီ $30-$100) ရရှိတာတွေ ပါဝင်ပါတယ်။ လက်ရှိမှာ remote recruiter တွေက CV ထက် GitHub profile နဲ့ contribution history ကို ပိုအလေးထားလာတာကြောင့် open source experience ရှိသူတစ်ယောက်ဟာ အချိန်မရွေး remote job နဲ့ freelance project တွေဆီ ချက်ချင်းကူးပြောင်းနိုင်တဲ့ အားသာချက်အပြည့်အဝ ရှိနေပြီး၊ ဒီလို Developer တစ်ယောက်ဖြစ်ဖို့ coding skill သာမက teamwork, documentation, licensing နဲ့ CI/CD knowledge တွေပါ ပိုင်နိုင်ထားဖို့လိုအပ်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Guide to Open Source Developer",
    "duration": "1 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 300000,
        "remark": "အပြီးအစီး"
      }
    ],
    "note": "(VCS, Docker, Cmake, Contibuting Open Source Project)"
  },
  "course_details": "Open Source Developer ဆိုတာကတော့ source code ကို လူအများနဲ့ အခမဲ့မျှဝေထားတဲ့ project တွေကို Git/GitHub လို collaboration tools တွေသုံးပြီး pull request တင်တာ၊ issue ဖြေရှင်းတာ၊ feature အသစ်တွေထည့်တာ စတဲ့နည်းလမ်းတွေနဲ့ ပူးပေါင်းတိုးတက်အောင် လုပ်ဆောင်ပေးသူ ဖြစ်ပါတယ်။ သူတို့ရဲ့ အဓိကလုပ်ငန်းတွေကတော့ bug တွေကို ပြင်ဆင်တာ၊ code review လုပ်တာ၊ documentation ရေးတာကနေ community ကိုကူညီတာအထိ ပါဝင်ပြီး၊ coding skill အပြင် teamwork skill ကလည်း မရှိမဖြစ် လိုအပ်ပါတယ်။"
}'::jsonb),
('basic-electronics-and-circuit-design', '{
  "slug": "basic-electronics-and-circuit-design",
  "course_id": "019",
  "title": "Basic Electronics and Circuit Design",
  "category": "Electronics",
  "duration": "3 months",
  "summary": "Explore electronic components, sensors and actuators, then design and simulate circuits and build a PCB.",
  "fees": [
    {
      "mode": "Recording + Teacher Guided",
      "amount": 350000,
      "basis": "course"
    },
    {
      "mode": "ZOOM Class",
      "amount": 500000,
      "basis": "course"
    },
    {
      "mode": "In-Campus",
      "amount": 700000,
      "basis": "course"
    }
  ],
  "modules": [
    "Electrical & Electronics Fundamentals",
    "Electronic Components",
    "Sensor & Actuator Basics",
    "Circuit Design & Simulation",
    "PCB Design & Implementation",
    "Mini Project"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "voltage,current,resistance,Power အကြောင်း၊ series & parallel circuits, power supplies စတဲ့ Electronics အခြေခံကစ၍ resistor,capacitr, transistor, relay တို့လို components အကြောင်းတွေ၊ sensor & actuator တွေြဖစ်တဲ့ IR, Ultrasonic, Motor လိုမျိုး hardware ပိုင်းတွေကို pratical နဲ့တကွလေ့လာရမှာဖစ်ပါတယ်။ \nCircuit Design ပိုင်းမှာဆိုလဲ schematic drawing ကစ simulation လုပ်ဖို့လိုအပ်တာတွေ power supply တွက်တွက်ချက်ဖို့လိုအပ်တာတွေ သင်ကြားပေးပီး ကိုယ်တိုင် PCB Layout ဖန်တီးနိုင်သည်ထိ သင်ကြားပေးသွားမှာဖြစ်ပါတယ်။ \nmini project တွေလဲ သင်တန်းသားတွေကိုယ်တိုင်လိုက်လုပ်ရမှာဖစ်တယ်။",
  "audience": "အီလက်ထရောနစ် အခြေခံမသိသေးသူများ \nစက်ရုပ်၊ IoT, Embedded Systems, AI Hardware Design စသည်တို့အတွက် အခြေခံပညာတစ်ခုလိုသူများ \nEngineering / Computer Science ကျောင်းသားများ \nMaker / Hobbyist များ \nROS / Robotics သို့တက်ရောက်မည့်သူများအတွက် အခြေခံတစ်ခုအဖြစ်",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Basic Electronics and Circuit Design",
    "duration": "2 Months",
    "fees": [
      {
        "label": "ZOOM Class",
        "amount": 400000
      },
      {
        "label": "In-Campus",
        "amount": 600000,
        "remark": "စမ်းသပ်ဖို့ ပစ္စည်းဖိုး အပါအဝင်"
      }
    ]
  },
  "course_details": "အခြေခံအီလက်ထရောနစ်အသိပညာမှ စ၍ လျှပ်စစ်စက်ပစ္စည်းများ၏ အလုပ်လုပ်ပုံ၊ Sensor နှင့် Actuator များ၏ သဘောတရားများကို နားလည်ပြီး စက်ရုပ်နဲ့ AI စနစ်များအတွက် လိုအပ်တဲ့ Circuit Design ကို ကိုယ်တိုင် ဖန်တီးပြုလုပ်နိုင်အောင် လေ့လာသင်ကြားပေးရန် ရည်ရွယ်ထားပါသည်။"
}'::jsonb),
('px4-drone', '{
  "slug": "px4-drone",
  "course_id": "020",
  "title": "PX4 Drone Course",
  "category": "Robotics",
  "duration": "",
  "summary": "",
  "fees": [],
  "modules": [],
  "availability": "not_opening",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "sheet1": {
    "title": "020 PX4 Drone Course ( NOT Opening )"
  }
}'::jsonb),
('digital-signal-processing', '{
  "slug": "digital-signal-processing",
  "course_id": "021",
  "title": "Digital Signal Processing for Robotics, AI",
  "category": "Signal Processing",
  "duration": "8 months",
  "summary": "Learn to filter and analyze signals from sensors, sound, images and motion for robotics and AI.",
  "fees": [
    {
      "mode": "Coming Soon",
      "amount": 400000,
      "basis": "course"
    }
  ],
  "modules": [
    "DSP Fundamentals",
    "Frequency Domain Analysis",
    "DSP for Robotics",
    "DSP for AI and Machine Learning",
    "Advanced Topics",
    "Mini Project"
  ],
  "availability": "coming_soon",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "-Digital Signal Processing (DSP) ဆိုတာဘာလဲ ဘယ်လိုနေရာတွေမှာအသုံးြပုြကတာလဲ \n-Signal ဘယ်နှစ်မျိုးရှိလဲ။ Sampling, Quantization တွေဘာ‌ကြောင့်လုပ်ရဖို့လိုအပ်တာလဲ။ \n- Frequency Spectrum analysis လုပ်ဖို့လိုတာလား frequency တွေ ကို transform ဘယ်လိုလုပ်ရမလဲ။ \n- Sensor Signals တွေမှာပါလာတဲ့ noise တွေကို ဘယ်လို filter တွေသုံးဖယ်ထုတ်သင့်လဲ \n- Robots တွေမှာ sensors တွေအများကြီး အသုံးပြုထားပီး sensor fusion ဘယ်လိုလုပ်မလဲ။ \n- Sensor Data တွေအားလုံးရယူတာလား filtering လုပ်ပီးယူရင် ဘယ်လိုဖစ်မလဲ။ \n-AI Models တွေမှာ signal preprocessing ဘယ်လိုလုပ်မလဲ။ \n- Time-Frequency Analysis လုပ်ဖို့လိုအပ်တာလား။ \nစတဲ့ နည်းပညာတွေကို လေ့လာနိုင်ပီး noise filtering and Odometry estimation လိုမျိုး mini projects တွေလဲ ပါဝင်မှာဖစ်တယ်။",
  "audience": "Engineers – Sensor data, encoder, IMU data များကို process လုပ်ချင်သူ \n\nAI / Machine Learning Learners – Signal, sound, motion data ကို model ထဲထည့်မယ်ဆိုသူ \n\nControl / Mechatronics Engineers – Real-time signal filtering လုပ်ချင်သူ \n\nProgrammers / Developers – Python / ROS2 / MATLAB နဲ့ DSP လုပ်ချင်သူ \n\nResearch Students – Sensor fusion, perception, or motion analysis လုပ်ချင်သူ",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Digital Signal Processing for Robotics, AI  ( coming soon )"
  },
  "course_details": "ဒီသင်တန်းမှာ Sensor data, sound, image, motion signal တို့ကို သုံးသပ်နိုင်အောင်၊ filter လုပ်နိုင်အောင်၊ feature ထုတ်နိုင်အောင် လေ့လာသင်ကြားရမှာဖြစ်ပါတယ်။ \n\nRobotics မှာဆိုရင် Sensor (IMU, Encoder, Camera, Lidar) data တွေက noise ပေါများလို့ DSP အသုံးပြုဖို့လိုပါတယ်။ \nAI system တွေမှာဆိုရင် Data ကို pre-processing & feature extraction လုပ်ဖို့ DSP သုံးပါတယ်။"
}'::jsonb),
('ai-crash-course', '{
  "slug": "ai-crash-course",
  "course_id": "022",
  "title": "AI Crash Course",
  "category": "Artificial Intelligence",
  "duration": "2 months",
  "summary": "Study Python, mathematics, computer vision, neural networks, reinforcement learning and natural language processing.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "Python Programming for AI Beginners",
    "Introduction to Computer Vision",
    "Math for AI: Linear Algebra Made Simple",
    "Math for AI: Calculus Without the Headache",
    "Machine Learning (with Udacity) Build your first smart systems.",
    "Cracking the Code of Neural Networks (ANN)",
    "Deep Dive into CNNs: Vision Meets Intelligence",
    "Understanding RNNs : Sequence Smarts for AI",
    "Reinforcement Learning: Train AI to make decisions and win",
    "Natural Language Processing: Teaching Machines to Talk"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "AI Engineering နယ်ပယ်ထဲက Career တွေကိုရွေးချယ်တော့မယ်ဆိုရင်တော့ AI ဘာသာရပ်တွေကို စောစောစီးစီး လေ့လာထားသင့်ပါပြီ ။\nHigh School ကျောင်းသားဘဝက လေ့လာတွက်ချက်ခဲ့ရတဲ့ Algebra, Calculus, Differential ကစလို AI ရဲ့ သဘောတရားတွေ၊ Machine Learning, Deep Learning နဲ့ Python programming တွေ ပေါင်းစပ်ပြီး လက်တွေ့အသုံးချနိုင်တဲ့အထိ အသေးစိတ်သင်ကြားပေးမှာဖြစ်လို AI ကိုစိတ်ဝင်စားတဲ့သူတွေ၊ စလေ့လာမဲ့သူတွေအတွက်တက်ဖိုအသင့်ဆုံး Course လေးပဲဖြစ်ပါတယ်။\n\nဒါ့အပြင် သင်ကြားပေးမဲ့ဆရာကလည်း AI နယ်ပယ်မှာအတွေ့အကြုံ (၈) နှစ်ကျော်ရှိတဲ့ ကျွမ်းကျင်သူတစ်ဦးဖြစ်ပါတယ်။ 2017 ခုနှစ်ကစပြီး Robot & AI ကို Research and Development လုပ်နေခဲ့တာကြောင့် AI ကိုအသေးစိတ်သေချာ‌သင်ပေးတာဖြစ်လိုမထိရောက်မှာစိတ်ပူစရာမလိုပါဘူး \n\nလေ့လာဖို အချိန်သီးသန့်မပေးနိုင်ကြတဲ့ သင်တန်းသူ/သားများ အ‌ဆင်ပြေအောင်  Google Classroom ကိုအသုံးပြုပြီး Video Lessons များကို Lifetime လေ့လာခွင့်ရအောင်စီစဉ်ထားပေးပါတယ်\n\nကိုယ်အားတဲ့အချိန်လေးထဲက  တစ်ရက်ကို ၂နာရီလောက်အချိန်ပေးလိုက်ရင်  ၂ လအတွင်း မှာ သင်ခန်းစာအားလုံး လေ့လာလိုပြီးရုံတင်မက  AI Engineering Field ထဲကို career တစ်ခုအဖြစ် ဆက်လက်လျှောက်လှမ်း သွားနိုင်ဖိုအတွက် လိုအပ်တဲ့ အခြေခံကောင်းများစွာရရှိနိုင်မှာဖြစ်ပါတယ်။",
  "audience": "AI (Artificial Intelligence) ဟာ  လူနေမှုပုံစံတွေ၊ လုပ်ငန်းတွေကို အများကြီးအထောက်အကူပြုနေတဲ့အပြင် တစ်ဖက်မှာလည်း AI Engineer, Machine Learning Enginner , AIOps Engineer, MLOps Engineer နဲ့ AI Developers စတဲ့ အလုပ်အကိုင်အခွင့်အလမ်းတွေလည်း အများကြီးထွက်ပေါ်လာပါတယ်...\n> AI နဲ့ Robotics နယ်ပယ်ကိုစတင်ဝင်ရောက်ချင်တဲ့သူလား?\n> AI ကို အခြေခံကစပြီး Specialist ဖြစ်တဲ့အထိသင်ယူချင်တဲ့သူလား?\n> Computer Science Students တစ်ယောက်လား?\n> IT Engineering ပိုင်းကိုစိတ်ဝင်စားတဲ့သူလား?\n> AI Algorithm နဲ့ Knowledge ပိုင်းဆိုင်ရာမှာ အားနည်းလို့ Level up လုပ်ဖို့ စိတ်ကူးနေတဲ့ Developer တစ်ယောက်လား?\n> AI ကိုအခြေခံပြီး Robots တွေကိုဖန်တီးချင်တဲ့သူလား?\n> AI ကိုလေ့လာချင်ပေမဲ့ ဘယ်ကစပြီးလေ့လာရမလဲမသိဘူး\n\n> Coursea, Udemy, Youtube သင်ခန်းစာတွေကနေ လေ့လာထားပေမယ့် ကျွမ်းကျင်မှုမရှိသေးဘူးလို ခံစားနေရသေးတယ်\n\n✴️Mathematics ရဲ့ domain concept နဲ့ AI Framework တွေနဲ့ ဆက်စပ် မစဉ်းစားနိုင်ဘူးဖြစ်နေတယ်ဆိုရင် ROM Robotics ရဲ့ AI Crash Course လေးကိုသာ Join လိုက်ပါ။🤗🤗\nဒီတော့ညီတိုညီမတိုက AI Engineering Field ထဲမှ career တစ်ခုခုကို change ချင်တာပဲဖြစ်ဖြစ်၊ လုပ်ငန်းခွင်ရဲ့ လိုအပ်ချက်ကြောင့် လေ့လာရတာမျိုးပဲဖြစ်ဖြစ်၊ စတင် လေ့လာဖိုစိတ်ကူးနေတယ်ဆိုရင်တော့ ဒီ course လေးက သင့်အတွက်ပါပဲ?",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "AI Crash Course",
    "duration": "2 Months",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 500000,
        "remark": "အပြီးအစီး"
      }
    ]
  },
  "course_details": "အနာဂတ်မှာ AI နဲ့ ပတ်သက်ပြီး အခွင့်အလမ်းသစ်တွေကို ရှာဖွေနေသူတွေအတွက် AI Engineering ရဲ့ အဓိက Mathematics Concepts များဖြစ်တဲ့ Algebra, Calculus တို့ကို အခြေခံကနေစပြီးသင်ကြားပေးမယ့်အပြင် နောက်ကွယ်မှာ အလုပ်လုပ်နေတဲ့ Algorithm တွေပါ တစ်ခါတည်း လေ့လာသင်ယူခွင့်ရမယ့် AI Crash Course အတန်းပဲဖြစ်ပါတယ်။"
}'::jsonb),
('reinforcement-learning-ai-agent-builder', '{
  "slug": "reinforcement-learning-ai-agent-builder",
  "course_id": "023",
  "title": "Reinforcement Learning AI Agent Builder Class",
  "category": "Artificial Intelligence",
  "duration": "3 months",
  "summary": "Build reinforcement learning agents using value functions, policy gradients and actor-critic methods.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "Agent, Environment, State,  Action,  Reward",
    "Supervised Learning and Unsupervised Learning",
    "Goal: Optimal Policy",
    "Markov Decision Process (MDP)",
    "Value Function &  Q-Function",
    "Bellman Equation",
    "Value-Based RL Algorithm",
    "Monte Carlo Methods",
    "Temporal Difference (TD) Learning",
    "Deep Reinforcement Learning (DRL)",
    "Deep Q-Networks (DQN)",
    "Policy Gradient Methods",
    "Actor-Critic Methods",
    "Advanced Policy Optimization",
    "Model-Based RL",
    "Exploration vs Exploitation",
    "Multi-Agent RL"
  ],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "Reinforcement Learning ဆိုတာ ခွေးလေးတစ်ကောင်ကို သင်ကြားပေးတဲ့ process နဲ့ တူပါတယ်။ ဥပမာ – ခွေးကို “ထိုင်” လို့ သင်ချင်ရင်, အစပိုင်းမှာ ခွေးကို “ထိုင်စမ်း” လို့ ပြောပြီး မထိုင်တဲ့ အခါ ဒဏ်ပေးတာမျိုးလုပ်ပြီး၊ ထိုင်လိုက်တဲ့အချိန်မှာတော့ ချက်ချင်း ဆုလာဒ်အနေနဲ့ မုန့်တစ်ခုခုကျွေးလိုက်တာမျိုး ဖြစ်ပါတယ်။ ခွေးက “ထိုင် = မုန့်” ဆိုတဲ့ reward system ကို လေ့လာသွားမယ်။ \"မထိုင် = ပစ်ဒဏ်\" ဆိုတဲ့ စနစ်ပါနားလည်သွားမယ်။ ဒီလိုနဲ့ ခွေးက experience → decision → reward → learning process နဲ့ တဖြည်းဖြည်း အကောင်းဆုံးအမူအရာ (optimal behavior) ကို လေ့ကျင့်သွားတာပဲ RL ရဲ့ အဓိက အချက်ဖြစ်တယ်။",
  "audience": "Reinforcement Learning (RL) ကို လေ့လာသင့်သူတွေထဲမှာ Computer Science, AI, Data Science ကျောင်းသားတွေ၊ Software Developer နဲ့ ML Engineer တွေ၊ Robotics နဲ့ Autonomous System တည်ဆောက်ချင်သူတွေ၊ Finance, Logistics, Healthcare လို နယ်ပယ်တွေမှာ Optimization လိုအပ်သူတွေ ပါဝင်ပြီး, AI နဲ့ Future Technology ကို စိတ်ဝင်စားတွေပါဝင်ပါတယ်။ RL က Decision-Making AI ကို တည်ဆောက်နိုင်စေတဲ့ အဓိကနည်းပညာ ဖြစ်ပြီး Robotics, Self-driving Cars, Finance Trading, Gaming AI, Healthcare စတဲ့ နယ်ပယ်တွေမှာ တကယ့်အသုံးချနေတာဖြစ်လို့  Future-proof Skillset တစ်ခုအနေနဲ့ လေ့လာထားသင့်ပါတယ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "flyer_footer": "We are proud to have already trained many students from Korea, London, Singapore, and Thailand \nwho have gone on to work as employees in IT and engineering, including robotics companies in other \ncountries. Our students have a deep understanding of the latest tools and technologies in the field of \nAI and robotics and are equipped with the skills and knowledge they need to pursue \nsuccessful careers in this exciting field.",
  "sheet1": {
    "title": "Reinforcement Learning AI",
    "fees": [
      {
        "label": "Recording + Teacher Guided",
        "amount": 350000
      },
      {
        "label": "Live",
        "amount": 500000
      }
    ]
  },
  "course_details": "Reinforcement Learning AI နယ်ပယ်ထဲက အထူးပေါင်းကူးနယ်ပယ်ဖြစ်ပြီး, agent တစ်ခုက environment ကို interact လုပ်သည့်အချိန်\nreward & penalty အပေါ်မူတည်ပြီး ‌agent ရဲ့ decision & making အဆင့်များကို တိုးတက်အောင် လေ့ကျင့်တဲ့နည်းပညာတစ်ခုဖြစ်ပါတယ်။ AI Agent တွေတည်ဆောက်တဲ့ နည်းပညာလို့ပြောလို့ရပါတယ်။"
}'::jsonb),
('nlp-transformer-architectures', '{
  "slug": "nlp-transformer-architectures",
  "course_id": "024",
  "title": "NLP Specialization with Transformer Architectures",
  "category": "Artificial Intelligence",
  "duration": "3 months",
  "summary": "Study attention, transformer architectures, tokenization and fine-tuning for natural language processing.",
  "fees": [
    {
      "mode": "Online Recording (Google Classroom) Class",
      "amount": 500000,
      "basis": "course"
    }
  ],
  "modules": [
    "Introduction to Modern NLP: Classical NLP vs Transformer-based NLP",
    "Review of Word Embeddings: Word2Vec, GloVe, ELMo",
    "Sequence Modeling Recap: RNN, LSTM, GRU",
    "Attention Mechanism: Concept and Motivation",
    "Scaled Dot-Product Attention: Step-by-step Computation",
    "Positional Encoding in Transformers: Why and How",
    "Transformer Architecture Overview: Encoder & Decoder Blocks",
    "Multi-head Attention Deep Dive",
    "Feed-forward Layers and Layer Normalization in Transformers",
    "Residual Connections and Training Stability",
    "Transformer Variants Overview: BERT, GPT, T5, RoBERTa",
    "Pretrained Language Models: Concepts and Benefits",
    "Pretraining Objectives: MLM, CLM, Seq2Seq",
    "Tokenization Strategies: BPE, WordPiece, SentencePiece",
    "Handling Special Tokens: CLS, SEP, PAD, MASK",
    "Long Sequence Management: Truncation, Sliding Window",
    "Task-specific Fine-tuning Overview: Classification, NER, QA, Summarization",
    "Transfer Learning Strategies: Freezing vs. Unfreezing Layers",
    "Hyperparameter Tuning for Fine-tuning Transformers",
    "Handling Small Datasets: Data Augmentation, Regularization"
  ],
  "availability": "coming_soon",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "description": "ဒီ course လေးက AI, Deep Learning, နှင့် Natural Language Processing နယ်ပယ်တွေမှာ အဆင့်မြင့်တဲ့နည်းပညာတစ်ခုဖြစ်ပြီး text စာသားတွေကို အခြေခံပြီး လုပ်ဆောင်ပေးတဲ့ နည်းပညာလို့ပြောလို့ရပါတယ်။ Word embeddings, attention mechanism, sequence modeling, positional encoding စသည့် အခြေခံအပိုင်းများကို နားလည်ထားရင် BERT, GPT, T5, RoBERTa စတဲ့ model တွေရဲ့ Transformer architectures ကို အသုံးပြုနိုင်သွားမှာဖြစ်ပြီးတော့ လုပ်ငန်းလိုအပ်ချက်အရ  fine-tune ပြန်လုပ်နိုင်မှာဖြစ်ပြီး  classification, sentiment analysis, question answering, summarization, translation အပိုင်းတွေမှာ ပြန်ပြီးအသုံးချနိုင်မှာဖြစ်ပါတယ်။ ကျွန်တော်တို့ယနေ့သုံးနေတဲ့ ChatGPT, Gemini တို့လို ကျွန်တော်တို့ လိုအပ်တဲ့ အသေးစား Language Model ကနေ အကြီးဆုံးထိ Fine Tuning ပြန်လုပ်ပြီး လုပ်ငန်းရဲ့ sectors တွေမှာ မှာပြန်လည်အသုံးချနိုင်တဲ့ နည်းပညာဖြစ်ပါတယ်။",
  "audience": "AI/ML engineers, researchers, software developers, domain experts (legal, healthcare, finance) နှင့် students များအတွက် လေ့လာလို့ကောင်းပြီးတော့ AI Agent/Assistant တစ်ခုဆောက်နိုင်တဲ့အထိ လမ်းကြောင်းတွေပွင့်သွားမှာဖြစ်ပါတယ်။",
  "prerequisites": "Machine Learning, Deep Learning Algorithms တို့နဲ့ , Neural Network တို့ကို နားလည်ထားဖို့လိုအပ်။",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  },
  "sheet1": {
    "title": "Transformer ( coming soon )"
  },
  "course_details": "ယနေ့ကျွန်တော်တို့ Transformer-based NLP နည်းပညာကို Google, OpenAI, Microsoft, Facebook AI စသည့် နည်းပညာကုမ္ပဏီများမှာ အသုံးပြုနေပြီး Siri, Alexa, ChatGPT ကဲ့သို့သော virtual assistants, semantic search, recommendation systems, healthcare text analysis, legal contract processing နှင့် educational applications စသည့် နယ်ပယ်များမှာ ပိုပြီးအသုံးချနေတာကို အသုံးပြုနေကြပြီးဖြစ်ပါတယ်။ Google AI Studio မှာ လည်း ဒီလို Transformer architecture ကိုပဲ အခြေခံပြီး Language Model တွေကိုတည်ဆောက်ထားတာဖြစ်ပါတယ်။"
}'::jsonb),
('ros2-moveit2-robot-arm-programming', '{
  "slug": "ros2-moveit2-robot-arm-programming",
  "course_id": "025",
  "title": "ROS2 Moveit2 Robot Arm Programming Course",
  "category": "Robotics",
  "duration": "",
  "summary": "",
  "fees": [],
  "modules": [],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  }
}'::jsonb),
('full-stack-system-architect', '{
  "slug": "full-stack-system-architect",
  "course_id": "026",
  "title": "Full Stack System Architect Course",
  "category": "Software Engineering",
  "duration": "",
  "summary": "",
  "fees": [],
  "modules": [],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "course_url": "https://deepblue.romdynamics.com/courses/026-full-stack-system-architect-class.html",
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  }
}'::jsonb),
('mathematics-for-robotics-and-ai', '{
  "slug": "mathematics-for-robotics-and-ai",
  "course_id": "027",
  "title": "Mathematics Foundation for Robotics, AI projects",
  "category": "Mathematics",
  "duration": "",
  "summary": "",
  "fees": [],
  "modules": [],
  "availability": "contact_to_confirm",
  "source_checked": "2026-12-14",
  "premium_credit": null,
  "discount": "Contact US",
  "contact": {
    "phones": [
      "09250074008",
      "09250074005"
    ],
    "facebook_page": "Deep Blue AI Lab",
    "website": "www.deepblue.romdynamics.com"
  }
}'::jsonb)
ON CONFLICT (slug) DO UPDATE SET data = EXCLUDED.data;
-- Course video outlines generated by import_outlines.py.
-- Source: 01_Courses_video_list.md and 02_diploma_courses.md.
-- Applied after the catalogue INSERT so both fresh and existing
-- databases keep the same outlines on every 02_courses restart.

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":633,"declared_videos":633,"sections":[{"title":"AMR 01 Linux System Foundation","videos":[],"children":[{"title":"Advanced Embedded Linux Online Course","videos":["01 Course_Introduction.mkv","02 UbuntuLinuxInstallingOnVritualBox.mp4","03 VirtualBoxSetting.mp4","04 File Structure.mp4"],"children":[]},{"title":"Chapter 1 Accessing the CLI","videos":["01 Access the CLI.mp4","02 Access the CLI(1).mp4","02 Access the CLI.mp4","03 Access the CLI(1).mp4","03 Access the CLI.mp4","04 Basic Command(1).mp4","04 Basic Command.mp4","05 Basic Command(1).mp4","05 Basic Command.mp4"],"children":[]},{"title":"Chapter 2 Managin File from CLI","videos":["01 CLI File Management.mp4","02 CLI File Management.mp4","03 CLI File Management.mp4"],"children":[]},{"title":"Chapter 3 Using man Command in Linux","videos":["01Reading Help.mp4","02Reading Help.mp4"],"children":[]},{"title":"Chapter 4 Creating, Viewing and Editing Text File","videos":["01 BasicVimTextEditor.mp4","02 BasicVimTextEditor.mp4","03 Output Redirecting.mp4","04 Output Redirecting.mp4"],"children":[]},{"title":"Chapter 5 Linux Users and Groups","videos":["01 Managing local users and groups.mp4","02 Managing local users and groups.mp4","03 Managing local users and groups.mp4","04 Managing local users and groups.mp4"],"children":[]},{"title":"Chapter 5 Password Aging","videos":["05Sudoer.mp4","06AgingControl.mp4","07AgingControl.mp4","08AgingControl.mp4","09AgingControl.mp4"],"children":[]},{"title":"Chapter 6 File Permission","videos":["01Permissions.mp4","02Permissions.mp4"],"children":[]},{"title":"Chapter 6 Special Permission","videos":["03Special Permissions.mp4","04Special Permissions.mp4","05Default Permissions.mp4"],"children":[]},{"title":"Chapter 7 Linux Process","videos":["01Process.avi","02Process Control.mp4","03Process Kill.mp4","04Process Kill.avi","05Monitoring.mp4","06Monitoring.mp4"],"children":[]},{"title":"Chapter 8 Linux Services and Daemons","videos":["01Control services and daemons.mp4","02Control services and daemons.mp4","03Control services and daemons.mp4"],"children":[]},{"title":"Chapter 9 SSH","videos":["01ssh.mp4","02 ssh.mp4"],"children":[]}],"type":"module"},{"title":"AMR 02 C++","videos":[],"children":[{"title":"Unit 1 C","videos":["1 - CodeBlock Installation Error.mp4","1- Mobile C install.mp4","2 - (For Computer) Install and Start Programming.mp4","2-Hello world.mp4","4-lesson Scanf-1.mp4","5-lesson Variableint-1.mp4","6-arithmetic Operator-1.mp4","7-lessonr Operator-1.mp4","8-lessonconif E-1.mp4","9-lesson Switch-1.mp4","10-lessonforloop-1.mp4"],"children":[]},{"title":"Unit 2 C","videos":["11-lessonwhileloop-1.mp4","12-lessondowhile-1.mp4","13 -G-lottery I.mp4","14 -G-lottery II.mp4","15 - G-lottery III.mp4","16 -G-lottery IV.mp4","17-G-lottery V.mp4","18 - Function Part I.mp4","19 - Function2-1.mp4","20 - Function3-1.mp4"],"children":[]},{"title":"Unit 3 C","videos":["21 - rand().mp4","22 - randCounting.mp4","23-sranddescription-1.mp4","24-srandegprogram-1.mp4","25-srandfixgame-1.mp4","26 - Enumeration Part I-1.mp4","27 - Enumeration Part Ii-1.mp4","28 - Global And Local-1.mp4","29- Actual And Formal-1.mp4","30 - Auto Storage Class-1.mp4"],"children":[]},{"title":"Unit 4 C","videos":["31 - Extern Storage Class.mp4","32 - Static Storage Class-1.mp4","33 - Register Storage Class-1.mp4","34 - Register Clock()-1.mp4","35 - Recursion.mp4","36 - RecursiveFunction.mp4","37 - Find Fact Iterativemethod.mp4"],"children":[]},{"title":"Unit 5 C","videos":["1 array part I.mp4","2 Array Part Ii Accessing Data-1.mp4","3 Array Part Iii Insert Data Scanf-1.mp4","4 Array Part IV frequency.mp4","5 Array Part V Pass Fun-1.mp4","6 Array P VI Largest.mp4","7 Array P Vii Largest Data-1.mp4"],"children":[]},{"title":"Unit 6 C","videos":["1 Char array 1.mp4","2 array Part II accessing data.mp4","3 - Char Check Alphabet-1.mp4","4 - Char Aeiou Amz Assigment-1.mp4"],"children":[]},{"title":"Unit 7 C","videos":["1 Conversion Bin To Dec.mp4","2 Conversion bin to Hexa.mp4","3 Binary To Hexa PartII.mp4","4 Binary To Octal Part 4.mp4","5 Decimal To Binary.mp4","6 Hexa To Binary Final.mp4"],"children":[]},{"title":"Unit 8 C","videos":["1 pointer.mp4","2 Pointers.mp4","3pointerArray.mp4","4 PointerArrayAddress.mp4","5 PointerCharArray.mp4","6 PointerArithmetic.mp4","7 PassByReference.mp4","8 SwapUsingPointer.mp4","9 FunctionReturnPointerVar.mp4","10 SizeofPointer.mp4","11 ArithmeticMemoryAddress.mp4","12 TypeCastingInPointer.mp4","13 LittleEndianAndBigEndian.mp4","14 ArrayTreatedAsPointer.mp4"],"children":[]},{"title":"Unit 9 C","videos":["1 Structure.mp4","2 StructPointer.mp4","3 StructManyData.mp4"],"children":[]},{"title":"Unit 10 C","videos":["1 DMAConcept.mp4","2 Malloc.mp4","3 Calloc.mp4","4 realloc.mp4","5 Dynamic Array.mp4"],"children":[]},{"title":"Unit 11  C","videos":["1 FileHandlingMechanism.mp4","2 FileHandlingMode.mp4","3 FileWchar.mp4","4 FputsAndFprintf.mp4","5 File Reading with Fgetc.mp4","6 FileReadingWithFgets.mp4","7 File Reading With Fscanf.mp4","8 FEOF.mp4"],"children":[]},{"title":"Unit 12 CPP","videos":["0 - CorCPP.mp4","2 - Uses and Application of Cpp.mp4","3 - Ide And First Program.mp4","4 - Introudue to Variable.mp4","5 - Varialbe Program.mp4","6 - Cin.mp4","7 - Using Operator.mp4","8 - Rule Of Operator Precedence.mp4","9 - Int Data Type.mp4","10 - Char And Stirng.mp4","11 - Const And Area,exam.mp4"],"children":[]},{"title":"Unit 13 CPP","videos":["O1 - Object and Classes.mp4","O2 - Classes And Menberdata.mp4","O3 - Constructor.mp4","O4 AccessSpecifier.mp4","O5 Protected.mp4","O6 ParameterizedConstructor.mp4","O7 CopyConstructor.mp4"],"children":[]},{"title":"Unit 15 CPP","videos":["1-BinarySearchCPP ( Sketch ).mp4","2 -BinarySearch-IterMethod.mp4","2-Sorting(BubbleSort).mp4","3 -BS-Recursive-cpp.mp4","4 -LinearSearch - Sketch.mp4","5 -LinearSearchIterMethod ( Program ).mp4","6 - Jump Search ( Sketch ).mp4","7 - JumpSearch ( Program ).mp4"],"children":[]},{"title":"Unit 16 CPP","videos":["1-BubbleSort ( Sketch ).mp4","2-Sorting(BubbleSort).mp4","3-BubbleSort-2.mp4","4-InsertionSort ( Sketch ).mp4","5- InsertionSort ( Program ).mp4","6 - Selection Sort ( Sketch ).mp4","7 -SelectionSort Program.mp4"],"children":[]},{"title":"Unit 17 CPP Final Unit by ROM Robotics","videos":["CPP Lecture 1 Intro by ROM Robotics.mp4","CPP Lecture 2 Core by ROM Robotics.mp4","CPP Lecture 3 Functions by ROM Robotics.mp4","CPP Lecture 4 STL by ROM Robotics.mp4","CPP Lecture 5 IO and Class by ROM Robotics.mp4","CPP Lecture 6 Class by ROM Robotics.mp4","CPP Lecture 7 OO Design by ROM Robotics.mp4","CPP Lecture 8 Memory mgmt by ROM Robotics.mp4","CPP Lecture 9 Templates by ROM Robotics.mp4"],"children":[{"title":"CPP Lecture 10 Concurrency Programming","videos":["01_C++ Concurrency Programming.mp4","02_C++ Concurrency Programming thread, join, detach.mp4","03_Thread and function Object.mp4","04_Thread and Variadic var.mp4","05_sync_async.mp4","06_threads&data_raced.mp4","07_mutex.mp4","08_deadlock&mutex.mp4","09_unique_lock&try_lock.mp4","10_shared_scoped_locks.mp4","11_condition_variable.mp4","12_condition_notify.mp4","13_asynchronous_programming.mp4","14_future&async.mp4","15_future_package_task.mp4","16_future_promise.mp4","17_shared_future.mp4","18_atomic_operation.mp4","19_semaphore_vs_mutex.mp4","20_binary_semaphore.mp4"],"children":[]}]}],"type":"module"},{"title":"AMR 03 ROS2 Basic & Intermediate","videos":["01 ROS2 Humble installation.mp4","02 ROS2 Humble testing.mp4","03 ROS2 Humble Topic.mp4","04 ROS2 Humble Service.mp4","05 ROS2 Humble Action.mp4","06 ROS2 Humble Param.mp4","07 ROS2 Humble Creating pkg.mp4","08 ROS2 Humble Launch.mp4","09 install_ros_extension_for_vscode.mp4","10 vscode ros extension.mp4","11 Writing ROS2  Publisher CPP.mp4","12 Writing ROS2  Subscriber CPP.mp4","13 Debug ros node cpp.mp4","14 Creating custom msg srv.mp4","15 Using Custom msg.mp4","16 Interface and Node in same pkg.mp4","17 Writing ros2 Service Client CPP.mp4","18 Writing ros2 Service Server CPP.mp4","19 ros2 parameter cpp.mp4","20 ros2 doctor.mp4","21 ROS2 tf2 Introduction.mp4","22 ROS2 tf2 static transform publisher.mp4","23 ROS2 tf2 Broadcaster.mp4","24 ROS2 tf listener part 1.mp4","25 ROS2 tf listener Code explains.mp4","26 ROS2 tf testing listener.mp4","27 ROS2 tf2 listener launch.mp4","28 ROS2 tf2 adding fixed frame.mp4","29 ROS2 tf2 adding dynamic frame.mp4","30 ROS2 tf and time.mp4","31 ROS2 tf and time travel.mp4","32 ROS2 tf Quternions in ROS2.mp4","33 ROS2 URDF.mp4","34 ROS2 URDF intro.mp4","35 ROS2 URDF multiple links.mp4","36 ROS2 URDF visual tag.mp4","37 ROS2 URDF physical tag.mp4","38 ROS2 URDF xacro format.mp4","39 ROS2 Launch Introduction.mp4","40 ROS2 URDF How to launch urdf.mp4","41  ROS2 Creating rom2109_description package.mp4","42 ROS2 rom2109_description and Rviz2.mp4","43 ROS2 rom2109_description sdf format.mp4","44 ROS2 rom2109_description Gazebo Simulation.mp4","45 ROS2 Testing DOLLY robot.mp4","46 ROS2 Launch DOLLY robot.mp4","47 ROS2 Testing PUPPER robot.mp4","48 ROS2 Launch PUPPER robot.mp4","49 ROS2 Outro.mp4"],"children":[{"title":"unused","videos":["39 ROS2 Simulation Ignition Intro.mp4","40 ROS2 Simulation Ignition visualize lidar.mp4","41 ROS2 Simulation ignition topic.mp4","42 ROS2 SDF Basic.mp4","43 ROS2 SDF Adding fuel robot model to ign.mp4","44 ROS2 SDF Adding sensors plugins.mp4","45 ROS2 SDF Adding lidar sensor.mp4","46 ROS2 SDF ign launch.mp4","47 ROS2 SDF urdf to sdf.mp4"],"children":[]}],"type":"module"},{"title":"AMR 04 Building Autonomous Mobile Robot","videos":["50 ROS 1 robot state publisher.mp4","51 ROS 1 ros_control.mp4","52 ROS 1 ros_control.mp4","53 ros2_control ROSCON2022.mp4","54 ros2_control documentation.mp4","55 ros2 control explain.mp4","56 ros2 control for simulation part 1.mp4","57 ros2 control for simulation part 2.mp4","58 ros2 control for simulation part 3.mp4","59 ros2_control exam.mp4","60 black_donut_answer.mp4","61 dshape_answer.mp4","62 dshape_firmware.mp4","63 dshape pid control.mp4","64 ros2 control hw robot.mp4","65 ros2 control hw robot dshape tutorial.mp4","66 ros2 control hw robot black_donut exam.mp4","67 ros2_control connection Checking Hardware Robot.mp4","68 ros2_control Tuning Hardware Robot.mp4","69 how diffdrive_stm32 package works.mp4","70 Change package name.mp4","71 diff_drive_kinematics.mp4","72 Controllers.mp4","73 robot velocity to wheels velocity.mp4","74 encoder counts to position and velocity.mp4","75 wheel vel pos to robot vel pos fk.mp4","76 rt kernel အသုံးပြုခြင်း.mp4","77 Composable Node Introduction.mp4","78 ROSCON 2019 Composable Nodes Presentation.mp4","79 writing_composable_node.mp4","80 Lifecycle nodes Introduction.mp4","81 lifecycle testing.mp4","82 lifecycle code.mp4","83 lifecycle code.mp4","84 Checking Transform Frame.mp4","85 ROM2109 Hardware.mp4","86 rom2109 Robot Assembling.mp4","87 editing lidar frame.mp4","88 ROM2109 Hardware Serial and Encoder Check.mp4","89 rom2109 rom_diff_drive_controller.mp4","90 rom2109 rom_diff_drive_controller.mp4","91 rom2109_description pkg.mp4","92 rom_2109_description pkg hardware check.mp4","93 rom2109_controller pkg.mp4","94 rom2109_controller pkg communication check.mp4","95 rom2109_controller pkg hardware and wheel rotate check.mp4","96 rom2109 robot tunning.mp4","97 slam toolbox Introduction.mp4","98 slam toolbox package install.mp4","99 Robot Computer Setup.mp4","100 slam toolbox launch.mp4"],"children":[{"title":"85 Simulation","videos":["85 rom2109_description package.mp4","86 rom2109_gazebo package.mp4"],"children":[]}],"type":"module"},{"title":"AMR 05 Embedded Programming","videos":[],"children":[{"title":"00 Intro","videos":["01 Introduction.mp4"],"children":[]},{"title":"01 Keil Setup and Debugging tools","videos":["01 Keil Setup.mp4","02 software pack install.mp4","03 create new project file.mp4","04 Debugging state.mp4","05 Flash & SRAM Memory.mp4"],"children":[]},{"title":"02 Memory map","videos":["01 memory map.mp4","02 Boot Process[ Optional ].mp4"],"children":[]},{"title":"03 Bus interface","videos":["01 Bus Interface.mp4","02 Bus Interface.mp4","03 Bus Matrix.mp4"],"children":[]},{"title":"04 Clock","videos":["01 Clock Introduction.mp4","02 Understanding Clock.mp4","03 How to measure Clock.mp4","04 STM32F3 Discovery HSI SYSCLK measurement.mp4","05 Clock and Peripherals.mp4","06 clock example for GPIOA peripheral ( HAL Programming ).mp4","07 clock example for ADC peripheral ( Register Programming ) [ OPTIONAL ].mp4","08 HSE as SYSCLK [ OPTIONAL ].mp4","09 HSE as SYSCLK [ OPTIONAL ].mp4","10 PLL as SYSCLK [ OPTIONAL ].mp4","11 PLL as SYSCLK and Clock Output measured by Oscilloscope [ OPTIONAL ].mp4","12 PLL code explains [ OPTIONAL ].mp4","13 PLL as SYSCLK ( Register level explains ) [ OPTIONAL ].mp4"],"children":[]},{"title":"05 MCU Vector Table, Interrupt Design, NVIC, Interrupt Handling","videos":["01 Understanding MCU Vector Table.mp4","02 Understanding MCU Vector Table Pratical.mp4","03 Understanding MCU Vector Table.mp4","04 Understanding EXTI Interrupt Design Intro.mp4","05 Understanding EXTI Interrupt Design GPIO( HAL ).mp4","06 MCU Interrupt Pending Register.mp4","07 MCU Interrupt Pending Register.mp4","08 MCU Interrupt ( Register Level Program ) [ Optional ].mp4"],"children":[]},{"title":"06 General","videos":["01 Understanding MCU Specific header file.mp4","02 volatile part 1.mp4","03 volatile part 2.mp4","04 cubeIDE SWO printf.mp4","05 plot variables.mp4"],"children":[]},{"title":"07 GPIO","videos":[],"children":[{"title":"01 Output Input","videos":["01 GPIO pins and port.mp4","02 GPIO behind the scene.mp4","03 GPIO Input Mode high impedance state.mp4","04 GPIO Input Mode pull up pull down state.mp4","05 GPIO Output Mode open drain state.mp4","06 GPIO Output Mode push pull state.mp4","07 Optmizing IO power consumption.mp4","08 GPIO programming structure.mp4","09 GPIO MODER Register.mp4","10 GPIO Output mode and speed registers.mp4","11 GPIO Output mode pull up down registers.mp4","12 GPIO clock.mp4","13 GPIO alternate function.mp4","14 HAL vs LL vs Register Programming.mp4","15 Learn from Reference manual.mp4","16 STM32F3 GPIO output ( Register Programming ).mp4.mp4","17 STM32F3 GPIO output ( HAL ) demo.mp4.mp4","18 ST YouTube Channel.mp4","19 1 GPIO output ( F3 Discovery with CubeMX ).mp4","19 2 GPIO output ( F4 Discovery and No CubeMX ).mp4","20 1 GPIO input ( F3 Discovery with CubeMX ).mp4","20 2 GPIO input ( F4 Discovery with No CubeMX ).mp4"],"children":[]},{"title":"02 Input Interrupt","videos":["21 Exploring How peripherals interrupts the processor via NVIC.mp4","22 GPIO irq numbers.mp4","23 Vector table and IRQ handlers.mp4","24 EXTI Registers.mp4","25 GPIO Interrupt Testing F3 Discovery (with CubeMX).mp4","26 GPIO Interrupt ( F4 Discovery without CubeMX ).mp4","27 GPIO Interrupt ( F4 Discovery with Register Level ) [ Optional ].mp4"],"children":[]}]},{"title":"08 Timer","videos":[],"children":[{"title":"01 Counter Mode","videos":["01 Timer Intro.mp4","02 Timer Types.mp4","03 Timer Availability ( Application Note ).mp4","04 Timer Availability Summary.mp4","05 Basic Timer.mp4","06 Timer Calculation.mp4","07 Timer Upcount HAL ( CubeMX ).mp4","08 Timer Upcount HAL ( without CubeMX ) [ Optional ].mp4","09 Timer Registers ( Reference Manual Reading ).mp4","10 Timer Upcount Register Programming [ Optional ].mp4"],"children":[]},{"title":"02 Input Capture","videos":["01 Timer input Capture Inro.mp4","02 Timer input Capture How work.mp4","03 Timer input capture code init (with cubemx).mp4","04 Timer input capture code config (with cubemx).mp4","05 Timer input capture Live Class.mp4"],"children":[]},{"title":"03 Output Compare","videos":["01 output compare Intro.mp4","02 output compare Exe.mp4","03 output compare Exe (with Cubemx).mp4","04 output compare pulse calculation.mp4","05 Output Compare.mp4"],"children":[]},{"title":"04 PWM","videos":["01 PWM Intro.mp4","02 PWM HAL ( with CUBEMX).mp4","03 PWM loop ( with CUBEMX).mp4","04 PWM four channels ( with CUBEMX).mp4","05 PWM four channels LEDs.mp4"],"children":[]},{"title":"05 Encoder","videos":["01 Rotary Encoder.mp4"],"children":[]}]},{"title":"09 SPI","videos":["01 SPI Introduction.mp4","02 SPI is cheap.mp4","03 SPI Polarity and Phase.mp4","04 SPI modes.mp4","05 SPI tx rx.mp4","06 SPI rx Interrupt.mp4","07 Pratical.mp4","08 SPI Accelerometer using BSP Library Part 1.mp4","09 SPI Accelerometer using BSP Library Part 2.mp4","10 SPI oled.mp4","11 SPI OLED PRATICAL.mp4"],"children":[]},{"title":"10 UART","videos":["01 UART USART Introduction.mp4","02 UART frame format, baud rate, syn bit.mp4","03 UART Priority bit.mp4","04 UART checking block diagram.mp4","05 UART Communication.mp4","06 UART Interrupt.mp4","07 MIT App Inventor for Android.mp4","08 UART for bluetooth.mp4","09 UART BLUETOOTH PRATICAL.mp4"],"children":[]},{"title":"11 ADC","videos":["01 ADC Intro.mp4","02 ADC single conversion.mp4","03 single conv continuous mode.mp4","04 single conv continuous mode IT.mp4","05 multi conv continuous mode DMA.mp4","06 Robot Controller Battery ADC Trigger from Timer.mp4"],"children":[]},{"title":"12 DMA","videos":[],"children":[{"title":"01 Intro","videos":["01 DMA Intro.mp4","02 DMA ( Master and Slave communication ).mp4","03 DMA ( Masters , Slaves and Bus Matrix ).mp4","04 DMA ( Concurrent data transfer using ARM and DMA ).mp4"],"children":[]},{"title":"02 GPIO DMA","videos":["01 DMA ( Exercise - polling and interrupt ).mp4","02 DMA ( LED Toggling - polling part 1 ).mp4","03 DMA ( LED Toggling - polling part 2 ).mp4","04 DMA ( LED Toggling - polling PRATICAL ).mp4","05 DMA ( LED Toggling - interrupt part 1 ).mp4","06 DMA ( LED Toggling - interrupt part 2 ).mp4"],"children":[]},{"title":"03 DMA Block Diagram","videos":["01 Master and Slave ports of DMA.mp4","02 DMA Streams.mp4","03 DMA request mapping.mp4","04 DMA Arbiter.mp4","05 DMA Arbiter.mp4","06 FIFO.mp4"],"children":[]}]},{"title":"13 CAN","videos":[],"children":[{"title":"01 CAN Introduction","videos":["01 CAN Introduction.mp4","02 CAN Features.mp4","03 CAN Summary of Features.mp4","04 What is CAN Node.mp4","05 CAN Differential Signaling.mp4","06 CAN Dominant and Recessive Signal State.mp4"],"children":[]},{"title":"02 CAN frame formats","videos":["01 CAN message format.mp4","02 Standard CAN VS extended CAN.mp4","03 CAN RTR, Ack bit.mp4","04 ACK Summary.mp4","05 EOF, IFS and SOF.mp4","06 CAN Remote Frame.mp4","07 CAN bit wise arbitration.mp4"],"children":[]},{"title":"03 STM32 bxCAN","videos":["01 STM32F4 CAN Introduction.mp4","02 STM32 bxCAN block diagram.mp4","03 STM32 bxCAN self test modes.mp4","04_2 STM32 bxCAN tx rx remap (  cubeMX  ).mp4","04 STM32 bxCAN bit timing project HAL (  cubeMX  ).mp4","05 STM32 bxCAN bit timing calculation HAL (  cubeMX  ).mp4","06 STM32 bxCAN loop back Init function HAL ( cubeMX ).mp4","07 STM32 bxCAN TX path.mp4","08 STM32 bxCAN loop back Mode TX function.mp4","09 STM32 bxCAN understanding operating modes.mp4","10_2 STM32 bxCAN MspInit function.mp4","10 STM32 bxCAN MspInit function.mp4","11 STM32 bxCAN loopback connection details.mp4","12 STM32 bxCAN loop back mode  Testing and Protocol decoding Pratical.mp4","13 STM32 bxCAN RX block diagram and acceptance filters.mp4"],"children":[]},{"title":"04 STM32 bxCAN Frame filtering","videos":["01 STM32 bxCAN Understanding bxCAN acceptance filtering.mp4","02 STM32 bxCAN filtering data structures.mp4","03 STM32 bxCAN loop back mode  Coding RX function.mp4","04 STM32 bxCAN filter config implementation tx rx.mp4"],"children":[]},{"title":"05 STM32 bxCAN interrupts","videos":["01 STM32 bxCAN Understanding Interrupt requests (IRQs).mp4","02 STM32 bxCAN Interrupt HAL part 1.mp4","03 STM32 bxCAN Interrupt HAL part 2.mp4","04 STM32 bxCAN Interrupt Pratical.mp4"],"children":[]},{"title":"06 STM32 bxCAN normal mode","videos":["01 bxCAN Normal mode Intro.mp4","02 bxCAN Normal mode Exercise Introduction.mp4","03 bxCAN Normal mode project setup ( CubeMX HAL ).mp4","04 bxCAN Normal mode CAN Code copy paste  ( HAL ).mp4","05 bxCAN Normal mode gpio code explain  ( HAL ).mp4","06 bxCAN Normal mode TX ( HAL ).mp4","07 bxCAN Normal mode TX check with Logic Analyzer.mp4","08 bxCAN Normal mode TX RX ACK or NACK.mp4","09 bxCAN Normal mode data frame tx rx (with pratical).mp4"],"children":[{"title":"RAW","videos":["09 bxCAN Normal mode RX Implementation ( HAL ).mp4","10 bxCAN Normal mode functions Implementation ( HAL ).mp4","11 bxCAN Normal Mode 4 seconds timer Implementation ( HAL ).mp4","12 Exercise  CAN Normal Node Testing- Part-11.mp4","13 bxCAN Acceptance Filtering ( HAL ).mp4"],"children":[]}]}]},{"title":"14 USB","videos":["01 USB Create Project.mp4","02 USB Transmit.mp4","03 USB Transmit.mp4","04 USB TX RX.mp4"],"children":[]},{"title":"15 IMU","videos":[],"children":[{"title":"01 IMU basic","videos":["01 cubeIDE SWO printf.mp4","02 plot variables.mp4","03 SPI theory.mp4","04 spi configuration for mpu9250 and icm20948.mp4","05 spi imu 9250 whoami.mp4","06 spi icm20948 whoami.mp4","07 register bank selection for icm20948.mp4","08_1 LIibrary copying ( Optional ).mp4","08_2  Library copying icm20948 ( Optional ).mp4","09 spi mpu gyro range.mp4","10 spi mpu accelero range.mp4","11 spi mpu9250 library  explanation.mp4","12 spi mpu9250 library create example  project.mp4","13 spi2 mpu9250 custom lib code part 1.mp4","14 spi2 mpu9250 custom lib code part 2.mp4","15 spi mpu magnetometer Introduction.mp4","16 mpu9250 magnetometer Initialization.mp4","17 mpu9250 magnetometer Initialization.mp4","18 Reading data from mpu9250 magnetometer.mp4"],"children":[]},{"title":"02 IMU data bias removal, normalization and scaling","videos":["19 mpu 9250 remove gyro bias.mp4","20 mpu 9250 gyro calibrate.mp4","21 mpu 9250 magneto bias introduction.mp4","22 timer.mp4","23 magnetometer bias rmoval.mp4","24 Normalization and Scaling of IMU data.mp4","25 ARM MATH library installation.mp4","26 Library Integration.mp4","27 Notion of Frames ( Unperfect ).mp4"],"children":[]}]},{"title":"80 Developer Guide","videos":[],"children":[{"title":"HAL Video Explains","videos":["01 FW TIM9.mp4","10 FW TIM9 GPIO.mp4"],"children":[]},{"title":"Register Level Video Explains","videos":["01_developer_course_gpio_exti.mp4"],"children":[]}]}],"type":"module"},{"title":"AMR 06 NAV2 SLAM","videos":["EKF စမ်းသပ်ချက် ၁.mp4","NAV2 - 01 Clone the repo.mp4","NAV2 - 02 Launch controllers.mp4","NAV2 - 03 Mapping ( Overview ).mp4","NAV2 - 04 Localization and Navigation ( Overview ) Part 1.mp4","NAV2 - 05 Localization and Navigation ( Overview ) Part 2.mp4","NAV2 - 06 Developer''s experiences.mp4","NAV2 - 07 Creating Maze Environment.mp4","NAV2 - 08 Using Maze world and Prepare tmux.mp4","NAV2 - 09 Slam Toolbox Mapping scan matcher error.mp4","NAV2 - 10 Cartographer Mapping scan matcher error.mp4","NAV2 - 11 ( Matlab Navigation ) What is Navigation.mp4","NAV2 - 12 ( Matlab Navigation ) Particle Filter.mp4","NAV2 - 13 ( Matlab Navigation ) SLAM [using Pose Graph Optimization].mp4","NAV2 - 14 Types of SLAM.mp4","NAV2 - 15 Intro and Probability Primer.mp4","NAV2 - 16 Recursive Bayes Filter.mp4","NAV2 - 17 Occupancy Grid Maps.mp4","NAV2 - 18 Locomotion.mp4","NAV2 - 19 Motion Model.mp4","NAV2 - 20 Observation Model.mp4","NAV2 - 21 Kalman Filter Overview.mp4","NAV2 - 22 Kalman Filter.mp4","NAV2 - 23 Extended Kalman Filter.mp4","NAV2 - 24 EKF Localization.mp4","NAV2 - 25 to add Particle Filter.mp4","NAV2 - 26 to add Particle Filter and Monte Carlo Localization.mp4","NAV2 - 27 to add Robot Control.mp4","NAV2 - 28 to add MPC ( Model predictive Control ).mp4","NAV2 - 29 SLAM Course Introduction.mp4","NAV2 - 30 SLAM Introduction.mp4","NAV2 - 31 Least Squares Basic Introduction.mp4","NAV2 - 32 PCL registration ( SVD ).mp4","NAV2 - 33 PCL registration ICP algorithm.mp4","NAV2 - 34 PCL registration ICP NonLinear Least Squares algorithm.mp4","NAV2 - 35 Graph-based SLAM using Pose Graphs.mp4","NAV2 - 36 Graph-based SLAM using Landmarks.mp4","NAV2 - 37 Bundle Adjustent.mp4","NAV2 - 38 Hierarchical Pose Graphs for SLAM.mp4","NAV2 - 39 Robust Least Square for Graph-Based SLAM Part 1.mp4","NAV2 - 40 Robust Least Square for Graph-Based SLAM Part 2.mp4"],"children":[],"type":"module"},{"title":"AMR 07 SLAM Tuning Guide and Cartographer","videos":["NAV2 - 41 Motivation.mp4","NAV2 - 42 Introduction.mp4","NAV2 - 43 Scan Matching.mp4","NAV2 - 44 ICP and Odometry.mp4","NAV2 - 45 ICP and Odometry Fusion.mp4","NAV2 - 46 ICP and Odometry data distribution.mp4","NAV2 - 47 Map.mp4","NAV2 - 48 Try Slam ( installing ).mp4","NAV2 - 49 Try Slam ( code ).mp4","NAV2 - 50 Try Slam ( code ).mp4","NAV2 - 51 Try Slam ( code ).mp4","NAV2 - 52 Try Slam ( test ).mp4","NAV2 - 53 Loop Detection.mp4","NAV2 - 54 Pose-Graph.mp4","NAV2 - 55 Pose Adjustment.mp4","NAV2 - 56 Corridor dataset ( test ).mp4","NAV2 - 57 Loop detection and pose adjustment ( code ).mp4","NAV2 - 58 Data acquisition.mp4","NAV2 - 59 Data acquisition from Gazebo Simulation.mp4","NAV2 - 60 Testing Data from Gazebo Simulation.mp4","NAV2 - 61 Parameters Adjustment Introduction.mp4","NAV2 - 62 Parameters Adjustment ( Compare Datas ).mp4","NAV2 - 63 Covariance Adjustment.mp4","NAV2 - 64 ROS2 Odometry Covariance Adjustment.mp4","NAV2 - 65 Cartographer ( Introduction ).mp4","NAV2 - 66 Cartographer ( Input ).mp4","NAV2 - 67 Cartographer ( Local SLAM ).mp4","NAV2 - 68 Cartographer ( Global SLAM ).mp4","NAV2 - 69 Cartographer ( How to evaluate ).mp4","NAV2 - 70 Cartographer ( Tuning Local SLAM and ceres scan matcher ).mp4","NAV2 - 71 Cartographer ( Tuning Gazebo Mapping ).mp4","NAV2 - 72 Cartographer ( Tuning Gazebo Mapping 5 rooms [keyboard vs rqt publisher] ).mp4","NAV2 - 73 Cartographer ( Issue 1 tf extrapolation problem ).mp4","NAV2 - 74 Cartographer ( Issue 2 optimize_every_n_nodes for pure localization ).mp4","NAV2 - 75 Cartographer ( Issue 3 speedup scan matching ).mp4"],"children":[],"type":"module"},{"title":"AMR 08 NAV2","videos":["01 Navigation2 Introduction.mp4","02 Navigation2 Input Output for Nav2.mp4","03 Navigation2 Installation.mp4","04 Navigation2 Action server and lifecycle nodes.mp4","05 Navigation2 Basic Concepts.mp4","06 Navigation2 BT Navigator.mp4","07 Navigation2 Costmap.mp4","08 Navigation2 Planner Server.mp4","09 Navigation2 Controller Server.mp4","10 Navigation2 BH Server and Smoother Server.mp4","11 Navigation2 Behavior Tree Introduction.mp4","12 Navigation2 Behavior Tree Nodes.mp4","13 Navigation2 Intro to ROS2 Specific Nodes.mp4","14 Navigation2 BT Pipeline Sequence Node.mp4","15 Navigation2 BT Recovery Node.mp4","16 Navigation2 BT RoundRobin Node.mp4","17 Navigation2 BT navigate_to_pose_w_replanning_and_recovery.mp4","18 Navigation2 install BehaviorTreeV3 and Groot2.mp4","19 Navigation2 Turtlebot3 Simulation BehaviorTreeV3 and Groot1.mp4"],"children":[],"type":"module"},{"title":"AMR 09 Using Industrial Mobile Robots","videos":[],"children":[{"title":"Bella Bot","videos":["01 Unboxing  review.mp4","02 settings review.mp4","03 Mapping Testing.mp4","04 Delivery Mode Testing.mp4","05 Recycling Mode Testing.mp4","06 Birthday Mode Testing.mp4","07 Cruise Mode Testing.mp4","08 Free Distribution Mode Testing.mp4","09 Mapping from Web UI.mp4","10 Setup Waypoints ၊ Route.mp4","11 Virtual world ၊ Navigation.mp4","12 Special Area.mp4","13 Mapping ( Android ).mp4","14 Navigation ( Android ).mp4"],"children":[]}],"type":"module"}]}'::jsonb, true)
WHERE slug = 'robotics-engineering' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":122,"declared_videos":122,"sections":[{"title":"Module_01","videos":["AI_1_Introduction.mp4","AI_2_ML_introduction.mp4","AI_3_Gray_scale.mp4","AI_4_RGB_channel.mp4","AI_5_HSV_Color_channel.mp4","AI_6_how_to_install_on_window.mp4","AI_7_Install_Octave_linux.mp4","AI_8_Install_Linux.mp4","AI_9_Img_read_write.mp4","AI_10_Opencv_import.mp4","AI_11_Matplotlib.mp4","AI_12_Img_with_Numpy.mp4","AI_13_Webcam.mp4","AI_14_Img_Segmentaion.mp4","AI_15_Img_Seg_2.mp4","AI_16_Hist_Equalize.mp4","AI_17_CV_filt_Operator.mp4","AI_18_Img_Smoothing.mp4","AI_19_Img_Sharpening.mp4","AI_20_Img_Sharp_with_kernel.mp4","AI_21_Edge_Detection_python.mp4","AI_22_Find_contour.mp4","AI_23_RGB_Detect.mp4","AI_24_CV_HSV_Detect.mp4","AI_25_CV_HSV_Detect_2.mp4","AI_26_Max_RGB_filter.mp4"],"children":[],"type":"module"},{"title":"Module_02","videos":["AI_27_raw_to_training_data.mp4","AI_28_raw_to_trainingdata_matlab.mp4","AI_29_KNN_1.mp4","AI_30_knn_training_data_matlab.mp4","AI_31_knn_testing_data_1.mp4","AI_32_knn_testing_data_2.mp4","AI_33 skimage io.mp4","AI_34 os (operating system).mp4","AI_35 edge operators.mp4","AI_36 edge operators 2.mp4","AI_37_Train_Test_Split.mp4","AI_38_Train_Test_Split_2.mp4","AI_39_Digit_Dataset code.mp4","AI_40_Principle_Component_Analysis_1D.mp4","AI_41_principle_component_analysis_covariance_2D.mp4","AI_42_Principle_of_Covariance_Analysis.mp4","AI_43_Principle_finding_Eigen_Value.mp4","AI_44_PrincipleComponentAnalysisFinding_EV_FV.mp4","AI_45_HOG_Intro.mp4","AI_46_Fruit_recog_1.mp4","AI_47_Fruit_recog_2.mp4","AI_48_Fruit_recog_3.mp4","AI_49_Fruit_recog_4.mp4","AI_50_Fruit_recog_5.mp4"],"children":[],"type":"module"},{"title":"Module_03","videos":["AI_51_linear_algebra_warmup_vector.mp4","AI_52_linear_algebra_vector_graphing.mp4","AI_53_linear_algebra_linear_combination.mp4","AI_54_Linear_combination.mp4","AI_55_linear_dependent_or_independent.mp4","AI_56_linear_dependent_or_independent_quiz.mp4","AI_57_System_of_Linear_Equations.mp4","AI_58_Quiz.mp4","AI_59_currency_problem.mp4","AI_60_linear_algebra_in_neural_network.mp4","AI_61_Limit_1.mp4","AI_62_power_Rule.mp4","AI_63_derivatives of exponential.mp4","AI_64_Implicit_Differentiation.mp4","AI_65_Multi_Variable_Function.mp4","AI_66_higher_order_partial_derivatives.mp4","AI_67_Calculus_in_NN1_Structure_in_NN.mp4","AI_68_Calculus_in_NN2_Gradient_Decent.mp4","AI_69_calculus_in_NN4_Backpass.mp4"],"children":[],"type":"module"},{"title":"Module_04","videos":["AI_70_Decision_tree_01.mp4","AI_71_Decision_tree_02.mp4","AI_72_Decision_tree_03.mp4","AI_73_Decision_Tree_04.mp4","AI_74_Decision_Tree_05.mp4","AI_87_Warnings.mp4"],"children":[],"type":"module"},{"title":"Module_05","videos":["AI 90 Linear Regression Project 1.mkv","AI 91 Linear Regression Project 2.mkv","AI 92 Logistics Regression.mkv","AI 93 Logistic Regression part2.mkv","AI 94 LR social ads 01.mkv","AI 95 LR social ads 02.mkv","AI 96 LR titanic 01.mkv","AI 97 LR titanic 02.mkv","AI 98 LR titanic 03.mkv"],"children":[],"type":"module"},{"title":"Prompt Engineering","videos":[],"children":[{"title":"AIBI Recording","videos":["Lesson1-bing image creator & microsoft account email.mp4","Lesson2_Microsoft copilot.mp4","Lesson3_Bing search engine.mp4","Lesson 4 Gemini.mp4","Lesson5_Stable Diffution.mp4","Lesson 5 Perplexity AI.mp4","Luma Video Creator lesson 8.mp4","Luna Video Creator (Dream Machine)Lesson 9.mp4","Microsoft Edge Bing Copilot lesson 7.mp4"],"children":[]}],"type":"module"},{"title":"Python For AI","videos":["01_install.mp4","02_Variable and Data Types.mp4","03_ControlStructure.mp4","04_Function.mp4","05_whileLoop.mp4","06_Random.mp4","07_forLoop.mp4","08_MemoryAllocationIntro.mp4","09_bitwiseAND.mp4","10 Xorandrightshift.mp4","11_Specialidentity.mp4","12_listSortMaxMin.mp4","13_ListHandling.mp4","14_FunToFun.mp4","15_keywOArgument.mp4","16_endofpositionalargument.mp4","17 LambdaOrAnonymours.mp4","18_parameter defaults.mp4","19_function annotation.mp4","20_Higher order.mp4","21_iterable.mp4","22_Inheritance and OOP Concepts.mp4","23_multipleInheritance.mp4","24_encapsulationProtected.mp4","25_polymorphismClassMethod.mp4","26_Abstraction.mp4","27_ClassObject.mp4","28_ ClassBuiltAttribute.mp4","29_ClassBuiltFunction.mp4"],"children":[],"type":"module"}]}'::jsonb, true)
WHERE slug = 'ai-engineering' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":8,"declared_videos":8,"sections":[{"title":"AMR 19 Developer Guide","videos":[],"children":[{"title":"01 Linux and GPG","videos":["01 GPG Encrypt Decrypt.mp4","02 GPG Export Import.mp4","03 GPG Adding Signature.mp4","04 Debian Release InRelease.mp4","05 Creating ROS2 Debian package.mp4","06 Generate GPG Key pair.mp4","07 Creating APT Repo using GitHub.mp4"],"children":[]},{"title":"02 Research from Reeman Waiter Robot","videos":["01 PCL_pointcloud_to_scan.mp4"],"children":[]}],"type":"module"}]}'::jsonb, true)
WHERE slug = 'robotics-engineering-second-year' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":412,"declared_videos":412,"sections":[{"title":"01 Embedded Linux","videos":["Embedded Linux Course.mp4"],"children":[{"title":"01 Linux Foundation","videos":[],"children":[{"title":"000 Introduction","videos":["01 Course_Introduction.mkv","02 UbuntuLinuxInstallingOnVritualBox.mp4","03 VirtualBoxSetting.mp4","04 File Structure.mp4"],"children":[]},{"title":"001 Basic CLI","videos":["01 Access the CLI.mp4","02 Access the CLI.mp4","03 Access the CLI.mp4","04 Basic Command.mp4","05 Basic Command.mp4"],"children":[]},{"title":"002 002 CLI file management","videos":["01 CLI File Management.mp4","02 CLI File Management.mp4","03 CLI File Management.mp4"],"children":[]},{"title":"003 Help","videos":["01Reading Help.mp4","02Reading Help.mp4"],"children":[]},{"title":"004 Text Editing","videos":["01 BasicVimTextEditor.mp4","02 BasicVimTextEditor.mp4","03 Output Redirecting.mp4","04 Output Redirecting.mp4"],"children":[]},{"title":"005 Local Users and Groups","videos":["01 Managing local users and groups.mp4","02 Managing local users and groups.mp4","03 Managing local users and groups.mp4","04 Managing local users and groups.mp4"],"children":[{"title":"06 Optional( Password Aging )","videos":["05Sudoer.mp4","06AgingControl.mp4","07AgingControl.mp4","08AgingControl.mp4","09AgingControl.mp4"],"children":[]}]},{"title":"006 File System Permission","videos":["01Permissions.mp4","02Permissions.mp4"],"children":[{"title":"03 Optional ( Special Permissions )","videos":["03Special Permissions.mp4","04Special Permissions.mp4","05Default Permissions.mp4"],"children":[]}]},{"title":"007 Process","videos":["01Process.avi","02Process Control.mp4","03Process Kill.mp4","04Process Kill.avi","05Monitoring.mp4","06Monitoring.mp4"],"children":[]},{"title":"008 Services and Daemon","videos":["01Control services and daemons.mp4","02Control services and daemons.mp4","03Control services and daemons.mp4"],"children":[]},{"title":"009 Open SSH","videos":["01ssh.mp4","02 ssh.mp4"],"children":[]},{"title":"010 Logs[Optional]","videos":["01 SystemLog(rsyslog).avi","02 journalLog.avi"],"children":[]},{"title":"011 Networking","videos":["01 Types Of Network Manager.mp4","02 Networking Commands .mp4","03 Deploy Network Configuration.mp4","04 Deploy Network Configuration.mp4","05 Name Resolution.mp4"],"children":[]},{"title":"012 Archiving","videos":["01tar.mp4","02 scp sftp rsync.mp4"],"children":[]},{"title":"013 Software Packages","videos":["01 Apt_Debian.mp4","02 Subscription.mp4","03 rpm.mp4","04 yum.mp4","05 Enable repo.mp4"],"children":[]},{"title":"014 Accessing Linux File System","videos":["01 Managing Links.mp4","02 Block Devices.mp4","03  Mount  umount Blocks Devices.mp4","04  Mount  umount Blocks Devices.mp4","05 Mount  umount Blocks Devices.mp4","06 Locate and Find.mp4","07 Find.mp4"],"children":[]},{"title":"015 Regular Expression","videos":["01UsingRegularExpressionWithGrep.mp4","02UsingRegularExpressionWithGrep.mp4","03UsingRegularExpressionWithGrep.mp4"],"children":[]},{"title":"016 Admin2 Editing Text with Vim","videos":["01 Vim command mode, extend mode, insert mode.avi","02 Vim cursor movement and replace text.avi","03 Vim delete copy paste.avi","04 Vim Visual mode, search,replace,undo-redo.avi"],"children":[]},{"title":"017 Admin2 Partation","videos":["01_Add_Virtual_HardDisk.mp4","02_fdisk.mp4","03_gdisk.mp4","04_permanent_mounting.mp4"],"children":[]},{"title":"018 Admin2 LVM","videos":["01_LVM Concepts.mp4","02_Create LV.mp4","03_Remove Volumes.mp4","04 LVM Exercise.mp4","05 LVM Extends.mp4","06_LVM Reduce.mp4"],"children":[]}]},{"title":"02 Embedded System Foundation","videos":[],"children":[{"title":"01 Embedded System Introduction","videos":["01 Embedded System Introduction.mkv"],"children":[]},{"title":"02 Embedded Software","videos":["02 Embedded Software.mkv"],"children":[]},{"title":"03 Embedded Hardware","videos":["03 Embedded Hardware.mkv"],"children":[]},{"title":"04 Embedded Linux Definition","videos":["04 Embedded Linux Definition.mp4"],"children":[]},{"title":"05 Micro Controllers","videos":["05 MicroControllers Intro.mp4","06 MCU Classification.mp4"],"children":[]}]},{"title":"03 Programming Basic & Build tools","videos":["30 C CPP Compilation Process.mp4","31 GNU Compilers in Linux.mp4","32 Hello world and objdump.mp4","33 GDB Introduction.mp4","34 Inspecting Variables.mp4","35 gdbtui.mp4","36 Makefile Introduction.mp4","37 Makefile pratical.mp4","38 CMAKE introduction.mp4","39 CMAKE include_directories.mp4","40 CMAKE set_message_if.mp4","41 CMAKE add_library.mp4","42 CMAKE variables.mp4","43 CMAKE config_file.mp4","44 CMAKE loop.mp4","45 CMAKE function_cache.mp4","46 CMAKE install.mp4","47 CMAKE file string execute_process.mp4","48 CMAKE find_package.mp4"],"children":[]},{"title":"04 Version Control System","videos":["01 Git Intro and how to commit.mp4","02 Git Ignore.mp4","03 Git Diff.mp4","04 Git push to remote.mp4","04 Git push to remote_for_del.mp4","05 Git Tag.mp4","06 Git Branch.mp4","07 Git merge.mp4","08 Git Rebase.mp4","09 Git and Protocols.mp4","10 Git Centralize vs Other workflows.mp4","11 Git for Private Small Team.mp4","12 Git for Private Managed Team.mp4","13 Git Public Fork.mkv","14 Git Public Email.mp4"],"children":[]},{"title":"05 Embedded Linux ( Traditional way )","videos":[],"children":[{"title":"01 Introduction","videos":[],"children":[{"title":"01 embedded_linux_motivation","videos":["01_embeddedLinux_motivation.mkv"],"children":[]},{"title":"02 embedded Linux definition and quick understanding","videos":["02 em lin definition and quick understanding.mkv"],"children":[]},{"title":"03 Types of embedded linux","videos":["03 types of em linux.mkv"],"children":[]}]},{"title":"02 boot sequence","videos":[],"children":[{"title":"01 Boot Sequence","videos":["01 boot sequence.mp4"],"children":[]},{"title":"02 raspberry pi boot sequence","videos":["02_Pi 4 boot process.mp4"],"children":[]},{"title":"03 Beaglebone black boot sequence","videos":["03_beaglebone black boot sequence.mp4"],"children":[]},{"title":"04 Full Boot Process","videos":["04 boot process more detail.mp4","05 boot process more detail ( Optional ).mp4"],"children":[]},{"title":"05 Prepare SD card","videos":["06 prepare SD card.mp4"],"children":[]}]},{"title":"03 QEMU","videos":["01 KVM QEMU installation.mp4","02 Ubuntu server on KVM.mp4"],"children":[]},{"title":"04 Toolchain","videos":["03 toolchain for beaglebone black.mp4","04 toolchain for Raspberrypi4.mp4","05 toolchain for QEMU.mp4"],"children":[{"title":"01 Toolchain Introduction","videos":["01_Toolchain.mov"],"children":[]},{"title":"02 toolchain for AVR","videos":["02 toolchain for AVR.mp4"],"children":[]}]},{"title":"05 Uboot","videos":["02 U-Boot for rpi4.mp4","03 Pi u-boot and Putty.mp4","04 essential of U-Boot.mp4","05 BareBox Introduction.mp4"],"children":[{"title":"01 uboot","videos":["01 U-Boot_for_qemu.mp4"],"children":[]}]},{"title":"06 Kernel","videos":["04 Building RPI linux kernel.mp4","05 Building linux kernel for QEMU arm.mp4"],"children":[{"title":"01 Choosing a linux kernel","videos":["01 Choosing a linux kernel.mkv"],"children":[]},{"title":"02 Configuring kernel","videos":["02 Configuring Linux Kernel.mp4"],"children":[]},{"title":"03 Building kernel","videos":["03 Building Linux Kernel.mp4"],"children":[]}]},{"title":"07 BusyBox","videos":["01 BusyBox Introduction.mp4","02 Building RPI File System.mp4","03 Building initramfs for RPI4.mp4","04 Booting RPI4.mkv","05 Qemu-x86.mp4"],"children":[]}]},{"title":"06 BuildRoot","videos":["01 BuildRoot Install.mp4","02 BuildRoot QuickStart.mp4","03 Buildroot Toolchains.mp4","04 BuildRoot Configuration(dev_and_init).mp4","05 BuildRoot Configuration(other_components).mp4","06 BuildRoot QEMU versatile.mp4","07 BuildRoot Usage 1.mp4","08 BuildRoot Usage 2.mp4","09 Custom Linux for PI4 using BR2.mp4"],"children":[]},{"title":"07 Yocto Project","videos":["01 Yocto Introduction.mkv","02 Yocto Core Components.mp4","03 Yocto hello world.mp4","04 Output ဖိုင်များကိုလေ့လာခြင်း.mp4","05 meta-raspberry pi ကိုလေ့လာခြင်း.mp4","06 SD card ကိုပြင်ဆင်ခြင်း.mp4","07 Copying System to SD card.mp4","08 Booting Yocto on RaspberryPi4.mp4","09 Understanding bitbake part 1.mp4","10 Understanding bitbake part 2.mp4","11 Understanding bitbake part 3.mp4","12 LocalConfiguration&IMAGE_INSTALL.mkv","13 custom_layer&basicVariable.mkv","14 meta-webserver.mkv","15 nginx-rpi4_64.mkv","16 nginx webservice loaded.mkv","17 initialized QT5 Layer with yocto.mkv","18 x11VNCisLoaded_meta-toolchain-qt5.mkv","19 infotainmentQt5AppLoading.mkv"],"children":[{"title":"BuildLogs","videos":["0001_boot2qt_nabieldBranch_failedwithQTEngineBuild.mkv","0002_Part01_QT5remotegdbsetupOnPi4_.mkv"],"children":[]}]},{"title":"09 Android System Programming","videos":[],"children":[{"title":"Chapter 2 Setting up the Development Environment","videos":["01 Introduction.mp4","02 Create AVD.mp4","03 prepare AOSP build envoronment and install repo.mp4","04 Initializing repo and downloading AOSP source tree.mp4"],"children":[]}]},{"title":"11 Hacking","videos":["01 Introduction to HW Hacking.mp4","02 Information Gathering.mp4","19 Information Gathering( Getting rootfs 1 from Encrypted fw ).mp4","20 Information Gathering( Getting rootfs 2 from Non-Encrypted fw ).mp4","21 to make video with nand dump firmware.mp4","21 ToMake Information Gathering( Getting rootfs 2 from dumped fw ).mp4"],"children":[]}],"type":"module"},{"title":"02 Embedded Programming (STM)","videos":[],"children":[{"title":"00 Intro","videos":["01 Introduction.mp4"],"children":[]},{"title":"01 Keil Setup and Debugging tools","videos":["01 Keil Setup.mp4","02 software pack install.mp4","03 create new project file.mp4","04 Debugging state.mp4","05 Flash & SRAM Memory.mp4"],"children":[]},{"title":"02 Memory map","videos":["01 memory map.mp4","02 Boot Process[ Optional ].mp4"],"children":[]},{"title":"03 Bus interface","videos":["01 Bus Interface.mp4","02 Bus Interface.mp4","03 Bus Matrix.mp4"],"children":[]},{"title":"04 Clock","videos":["01 Clock Introduction.mp4","02 Understanding Clock.mp4","03 How to measure Clock.mp4","04 STM32F3 Discovery HSI SYSCLK measurement.mp4","05 Clock and Peripherals.mp4","06 clock example for GPIOA peripheral ( HAL Programming ).mp4","07 clock example for ADC peripheral ( Register Programming ) [ OPTIONAL ].mp4","08 HSE as SYSCLK [ OPTIONAL ].mp4","09 HSE as SYSCLK [ OPTIONAL ].mp4","10 PLL as SYSCLK [ OPTIONAL ].mp4","11 PLL as SYSCLK and Clock Output measured by Oscilloscope [ OPTIONAL ].mp4","12 PLL code explains [ OPTIONAL ].mp4","13 PLL as SYSCLK ( Register level explains ) [ OPTIONAL ].mp4"],"children":[]},{"title":"05 MCU Vector Table, Interrupt Design, NVIC, Interrupt Handling","videos":["01 Understanding MCU Vector Table.mp4","02 Understanding MCU Vector Table Pratical.mp4","03 Understanding MCU Vector Table.mp4","04 Understanding EXTI Interrupt Design Intro.mp4","05 Understanding EXTI Interrupt Design GPIO( HAL ).mp4","06 MCU Interrupt Pending Register.mp4","07 MCU Interrupt Pending Register.mp4","08 MCU Interrupt ( Register Level Program ) [ Optional ].mp4"],"children":[]},{"title":"06 General","videos":["01 Understanding MCU Specific header file.mp4","02 volatile part 1.mp4","03 volatile part 2.mp4","04 cubeIDE SWO printf.mp4","05 plot variables.mp4"],"children":[]},{"title":"07 GPIO","videos":[],"children":[{"title":"01 Output Input","videos":["01 GPIO pins and port.mp4","02 GPIO behind the scene.mp4","03 GPIO Input Mode high impedance state.mp4","04 GPIO Input Mode pull up pull down state.mp4","05 GPIO Output Mode open drain state.mp4","06 GPIO Output Mode push pull state.mp4","07 Optmizing IO power consumption.mp4","08 GPIO programming structure.mp4","09 GPIO MODER Register.mp4","10 GPIO Output mode and speed registers.mp4","11 GPIO Output mode pull up down registers.mp4","12 GPIO clock.mp4","13 GPIO alternate function.mp4","14 HAL vs LL vs Register Programming.mp4","15 Learn from Reference manual.mp4","16 STM32F3 GPIO output ( Register Programming ).mp4.mp4","17 STM32F3 GPIO output ( HAL ) demo.mp4.mp4","18 ST YouTube Channel.mp4","19 1 GPIO output ( F3 Discovery with CubeMX ).mp4","19 2 GPIO output ( F4 Discovery and No CubeMX ).mp4","20 1 GPIO input ( F3 Discovery with CubeMX ).mp4","20 2 GPIO input ( F4 Discovery with No CubeMX ).mp4"],"children":[]},{"title":"02 Input Interrupt","videos":["21 Exploring How peripherals interrupts the processor via NVIC.mp4","22 GPIO irq numbers.mp4","23 Vector table and IRQ handlers.mp4","24 EXTI Registers.mp4","25 GPIO Interrupt Testing F3 Discovery (with CubeMX).mp4","26 GPIO Interrupt ( F4 Discovery without CubeMX ).mp4","27 GPIO Interrupt ( F4 Discovery with Register Level ) [ Optional ].mp4"],"children":[]}]},{"title":"08 Timer","videos":[],"children":[{"title":"01 Counter Mode","videos":["01 Timer Intro.mp4","02 Timer Types.mp4","03 Timer Availability ( Application Note ).mp4","04 Timer Availability Summary.mp4","05 Basic Timer.mp4","06 Timer Calculation.mp4","07 Timer Upcount HAL ( CubeMX ).mp4","08 Timer Upcount HAL ( without CubeMX ) [ Optional ].mp4","09 Timer Registers ( Reference Manual Reading ).mp4","10 Timer Upcount Register Programming [ Optional ].mp4"],"children":[]},{"title":"02 Input Capture","videos":["01 Timer input Capture Inro.mp4","02 Timer input Capture How work.mp4","03 Timer input capture code init (with cubemx).mp4","04 Timer input capture code config (with cubemx).mp4","05 Timer input capture Live Class.mp4"],"children":[]},{"title":"03 Output Compare","videos":["01 output compare Intro.mp4","02 output compare Exe.mp4","03 output compare Exe (with Cubemx).mp4","04 output compare pulse calculation.mp4","05 Output Compare.mp4"],"children":[]},{"title":"04 PWM","videos":["01 PWM Intro.mp4","02 PWM HAL ( with CUBEMX).mp4","03 PWM loop ( with CUBEMX).mp4","04 PWM four channels ( with CUBEMX).mp4","05 PWM four channels LEDs.mp4"],"children":[]},{"title":"05 Encoder","videos":["01 Rotary Encoder.mp4"],"children":[]}]},{"title":"09 SPI","videos":["01 SPI Introduction.mp4","02 SPI is cheap.mp4","03 SPI Polarity and Phase.mp4","04 SPI modes.mp4","05 SPI tx rx.mp4","06 SPI rx Interrupt.mp4","07 Pratical.mp4","08 SPI Accelerometer using BSP Library Part 1.mp4","09 SPI Accelerometer using BSP Library Part 2.mp4","10 SPI oled.mp4","11 SPI OLED PRATICAL.mp4"],"children":[]},{"title":"10 UART","videos":["01 UART USART Introduction.mp4","02 UART frame format, baud rate, syn bit.mp4","03 UART Priority bit.mp4","04 UART checking block diagram.mp4","05 UART Communication.mp4","06 UART Interrupt.mp4","07 MIT App Inventor for Android.mp4","08 UART for bluetooth.mp4","09 UART BLUETOOTH PRATICAL.mp4"],"children":[]},{"title":"11 ADC","videos":["01 ADC Intro.mp4","02 ADC single conversion.mp4","03 single conv continuous mode.mp4","04 single conv continuous mode IT.mp4","05 multi conv continuous mode DMA.mp4","06 Robot Controller Battery ADC Trigger from Timer.mp4"],"children":[]},{"title":"12 DMA","videos":[],"children":[{"title":"01 Intro","videos":["01 DMA Intro.mp4","02 DMA ( Master and Slave communication ).mp4","03 DMA ( Masters , Slaves and Bus Matrix ).mp4","04 DMA ( Concurrent data transfer using ARM and DMA ).mp4"],"children":[]},{"title":"02 GPIO DMA","videos":["01 DMA ( Exercise - polling and interrupt ).mp4","02 DMA ( LED Toggling - polling part 1 ).mp4","03 DMA ( LED Toggling - polling part 2 ).mp4","04 DMA ( LED Toggling - polling PRATICAL ).mp4","05 DMA ( LED Toggling - interrupt part 1 ).mp4","06 DMA ( LED Toggling - interrupt part 2 ).mp4"],"children":[]},{"title":"03 DMA Block Diagram","videos":["01 Master and Slave ports of DMA.mp4","02 DMA Streams.mp4","03 DMA request mapping.mp4","04 DMA Arbiter.mp4","05 DMA Arbiter.mp4","06 FIFO.mp4"],"children":[]}]},{"title":"13 CAN","videos":[],"children":[{"title":"01 CAN Introduction","videos":["01 CAN Introduction.mp4","02 CAN Features.mp4","03 CAN Summary of Features.mp4","04 What is CAN Node.mp4","05 CAN Differential Signaling.mp4","06 CAN Dominant and Recessive Signal State.mp4"],"children":[]},{"title":"02 CAN frame formats","videos":["01 CAN message format.mp4","02 Standard CAN VS extended CAN.mp4","03 CAN RTR, Ack bit.mp4","04 ACK Summary.mp4","05 EOF, IFS and SOF.mp4","06 CAN Remote Frame.mp4","07 CAN bit wise arbitration.mp4"],"children":[]},{"title":"03 STM32 bxCAN","videos":["01 STM32F4 CAN Introduction.mp4","02 STM32 bxCAN block diagram.mp4","03 STM32 bxCAN self test modes.mp4","04_2 STM32 bxCAN tx rx remap (  cubeMX  ).mp4","04 STM32 bxCAN bit timing project HAL (  cubeMX  ).mp4","05 STM32 bxCAN bit timing calculation HAL (  cubeMX  ).mp4","06 STM32 bxCAN loop back Init function HAL ( cubeMX ).mp4","07 STM32 bxCAN TX path.mp4","08 STM32 bxCAN loop back Mode TX function.mp4","09 STM32 bxCAN understanding operating modes.mp4","10_2 STM32 bxCAN MspInit function.mp4","10 STM32 bxCAN MspInit function.mp4","11 STM32 bxCAN loopback connection details.mp4","12 STM32 bxCAN loop back mode  Testing and Protocol decoding Pratical.mp4","13 STM32 bxCAN RX block diagram and acceptance filters.mp4"],"children":[]},{"title":"04 STM32 bxCAN Frame filtering","videos":["01 STM32 bxCAN Understanding bxCAN acceptance filtering.mp4","02 STM32 bxCAN filtering data structures.mp4","03 STM32 bxCAN loop back mode  Coding RX function.mp4","04 STM32 bxCAN filter config implementation tx rx.mp4"],"children":[]},{"title":"05 STM32 bxCAN interrupts","videos":["01 STM32 bxCAN Understanding Interrupt requests (IRQs).mp4","02 STM32 bxCAN Interrupt HAL part 1.mp4","03 STM32 bxCAN Interrupt HAL part 2.mp4","04 STM32 bxCAN Interrupt Pratical.mp4"],"children":[]},{"title":"06 STM32 bxCAN normal mode","videos":["01 bxCAN Normal mode Intro.mp4","02 bxCAN Normal mode Exercise Introduction.mp4","03 bxCAN Normal mode project setup ( CubeMX HAL ).mp4","04 bxCAN Normal mode CAN Code copy paste  ( HAL ).mp4","05 bxCAN Normal mode gpio code explain  ( HAL ).mp4","06 bxCAN Normal mode TX ( HAL ).mp4","07 bxCAN Normal mode TX check with Logic Analyzer.mp4","08 bxCAN Normal mode TX RX ACK or NACK.mp4","09 bxCAN Normal mode data frame tx rx (with pratical).mp4"],"children":[{"title":"RAW","videos":["09 bxCAN Normal mode RX Implementation ( HAL ).mp4","10 bxCAN Normal mode functions Implementation ( HAL ).mp4","11 bxCAN Normal Mode 4 seconds timer Implementation ( HAL ).mp4","12 Exercise  CAN Normal Node Testing- Part-11.mp4","13 bxCAN Acceptance Filtering ( HAL ).mp4"],"children":[]}]}]},{"title":"14 USB","videos":["01 USB Create Project.mp4","02 USB Transmit.mp4","03 USB Transmit.mp4","04 USB TX RX.mp4"],"children":[]},{"title":"15 IMU","videos":[],"children":[{"title":"01 IMU basic","videos":["01 cubeIDE SWO printf.mp4","02 plot variables.mp4","03 SPI theory.mp4","04 spi configuration for mpu9250 and icm20948.mp4","05 spi imu 9250 whoami.mp4","06 spi icm20948 whoami.mp4","07 register bank selection for icm20948.mp4","08_1 LIibrary copying ( Optional ).mp4","08_2  Library copying icm20948 ( Optional ).mp4","09 spi mpu gyro range.mp4","10 spi mpu accelero range.mp4","11 spi mpu9250 library  explanation.mp4","12 spi mpu9250 library create example  project.mp4","13 spi2 mpu9250 custom lib code part 1.mp4","14 spi2 mpu9250 custom lib code part 2.mp4","15 spi mpu magnetometer Introduction.mp4","16 mpu9250 magnetometer Initialization.mp4","17 mpu9250 magnetometer Initialization.mp4","18 Reading data from mpu9250 magnetometer.mp4"],"children":[]},{"title":"02 IMU data bias removal, normalization and scaling","videos":["19 mpu 9250 remove gyro bias.mp4","20 mpu 9250 gyro calibrate.mp4","21 mpu 9250 magneto bias introduction.mp4","22 timer.mp4","23 magnetometer bias rmoval.mp4","24 Normalization and Scaling of IMU data.mp4","25 ARM MATH library installation.mp4","26 Library Integration.mp4","27 Notion of Frames ( Unperfect ).mp4"],"children":[]}]},{"title":"80 Developer Guide","videos":[],"children":[{"title":"HAL Video Explains","videos":["01 FW TIM9.mp4","10 FW TIM9 GPIO.mp4"],"children":[]},{"title":"Register Level Video Explains","videos":["01_developer_course_gpio_exti.mp4"],"children":[]}]}],"type":"module"}]}'::jsonb, true)
WHERE slug = 'embedded-engineering' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":305,"declared_videos":305,"sections":[{"title":"AMR 01 Linux System Foundation","videos":[],"children":[{"title":"Advanced Embedded Linux Online Course","videos":["01 Course_Introduction.mkv","02 UbuntuLinuxInstallingOnVritualBox.mp4","03 VirtualBoxSetting.mp4","04 File Structure.mp4"],"children":[]},{"title":"Chapter 1 Accessing the CLI","videos":["01 Access the CLI.mp4","02 Access the CLI(1).mp4","02 Access the CLI.mp4","03 Access the CLI(1).mp4","03 Access the CLI.mp4","04 Basic Command(1).mp4","04 Basic Command.mp4","05 Basic Command(1).mp4","05 Basic Command.mp4"],"children":[]},{"title":"Chapter 2 Managin File from CLI","videos":["01 CLI File Management.mp4","02 CLI File Management.mp4","03 CLI File Management.mp4"],"children":[]},{"title":"Chapter 3 Using man Command in Linux","videos":["01Reading Help.mp4","02Reading Help.mp4"],"children":[]},{"title":"Chapter 4 Creating, Viewing and Editing Text File","videos":["01 BasicVimTextEditor.mp4","02 BasicVimTextEditor.mp4","03 Output Redirecting.mp4","04 Output Redirecting.mp4"],"children":[]},{"title":"Chapter 5 Linux Users and Groups","videos":["01 Managing local users and groups.mp4","02 Managing local users and groups.mp4","03 Managing local users and groups.mp4","04 Managing local users and groups.mp4"],"children":[]},{"title":"Chapter 5 Password Aging","videos":["05Sudoer.mp4","06AgingControl.mp4","07AgingControl.mp4","08AgingControl.mp4","09AgingControl.mp4"],"children":[]},{"title":"Chapter 6 File Permission","videos":["01Permissions.mp4","02Permissions.mp4"],"children":[]},{"title":"Chapter 6 Special Permission","videos":["03Special Permissions.mp4","04Special Permissions.mp4","05Default Permissions.mp4"],"children":[]},{"title":"Chapter 7 Linux Process","videos":["01Process.avi","02Process Control.mp4","03Process Kill.mp4","04Process Kill.avi","05Monitoring.mp4","06Monitoring.mp4"],"children":[]},{"title":"Chapter 8 Linux Services and Daemons","videos":["01Control services and daemons.mp4","02Control services and daemons.mp4","03Control services and daemons.mp4"],"children":[]},{"title":"Chapter 9 SSH","videos":["01ssh.mp4","02 ssh.mp4"],"children":[]}]},{"title":"AMR 02 C++","videos":[],"children":[{"title":"Unit 1 C","videos":["1 - CodeBlock Installation Error.mp4","1- Mobile C install.mp4","2 - (For Computer) Install and Start Programming.mp4","2-Hello world.mp4","4-lesson Scanf-1.mp4","5-lesson Variableint-1.mp4","6-arithmetic Operator-1.mp4","7-lessonr Operator-1.mp4","8-lessonconif E-1.mp4","9-lesson Switch-1.mp4","10-lessonforloop-1.mp4"],"children":[]},{"title":"Unit 2 C","videos":["11-lessonwhileloop-1.mp4","12-lessondowhile-1.mp4","13 -G-lottery I.mp4","14 -G-lottery II.mp4","15 - G-lottery III.mp4","16 -G-lottery IV.mp4","17-G-lottery V.mp4","18 - Function Part I.mp4","19 - Function2-1.mp4","20 - Function3-1.mp4"],"children":[]},{"title":"Unit 3 C","videos":["21 - rand().mp4","22 - randCounting.mp4","23-sranddescription-1.mp4","24-srandegprogram-1.mp4","25-srandfixgame-1.mp4","26 - Enumeration Part I-1.mp4","27 - Enumeration Part Ii-1.mp4","28 - Global And Local-1.mp4","29- Actual And Formal-1.mp4","30 - Auto Storage Class-1.mp4"],"children":[]},{"title":"Unit 4 C","videos":["31 - Extern Storage Class.mp4","32 - Static Storage Class-1.mp4","33 - Register Storage Class-1.mp4","34 - Register Clock()-1.mp4","35 - Recursion.mp4","36 - RecursiveFunction.mp4","37 - Find Fact Iterativemethod.mp4"],"children":[]},{"title":"Unit 5 C","videos":["1 array part I.mp4","2 Array Part Ii Accessing Data-1.mp4","3 Array Part Iii Insert Data Scanf-1.mp4","4 Array Part IV frequency.mp4","5 Array Part V Pass Fun-1.mp4","6 Array P VI Largest.mp4","7 Array P Vii Largest Data-1.mp4"],"children":[]},{"title":"Unit 6 C","videos":["1 Char array 1.mp4","2 array Part II accessing data.mp4","3 - Char Check Alphabet-1.mp4","4 - Char Aeiou Amz Assigment-1.mp4"],"children":[]},{"title":"Unit 7 C","videos":["1 Conversion Bin To Dec.mp4","2 Conversion bin to Hexa.mp4","3 Binary To Hexa PartII.mp4","4 Binary To Octal Part 4.mp4","5 Decimal To Binary.mp4","6 Hexa To Binary Final.mp4"],"children":[]},{"title":"Unit 8 C","videos":["1 pointer.mp4","2 Pointers.mp4","3pointerArray.mp4","4 PointerArrayAddress.mp4","5 PointerCharArray.mp4","6 PointerArithmetic.mp4","7 PassByReference.mp4","8 SwapUsingPointer.mp4","9 FunctionReturnPointerVar.mp4","10 SizeofPointer.mp4","11 ArithmeticMemoryAddress.mp4","12 TypeCastingInPointer.mp4","13 LittleEndianAndBigEndian.mp4","14 ArrayTreatedAsPointer.mp4"],"children":[]},{"title":"Unit 9 C","videos":["1 Structure.mp4","2 StructPointer.mp4","3 StructManyData.mp4"],"children":[]},{"title":"Unit 10 C","videos":["1 DMAConcept.mp4","2 Malloc.mp4","3 Calloc.mp4","4 realloc.mp4","5 Dynamic Array.mp4"],"children":[]},{"title":"Unit 11  C","videos":["1 FileHandlingMechanism.mp4","2 FileHandlingMode.mp4","3 FileWchar.mp4","4 FputsAndFprintf.mp4","5 File Reading with Fgetc.mp4","6 FileReadingWithFgets.mp4","7 File Reading With Fscanf.mp4","8 FEOF.mp4"],"children":[]},{"title":"Unit 12 CPP","videos":["0 - CorCPP.mp4","2 - Uses and Application of Cpp.mp4","3 - Ide And First Program.mp4","4 - Introudue to Variable.mp4","5 - Varialbe Program.mp4","6 - Cin.mp4","7 - Using Operator.mp4","8 - Rule Of Operator Precedence.mp4","9 - Int Data Type.mp4","10 - Char And Stirng.mp4","11 - Const And Area,exam.mp4"],"children":[]},{"title":"Unit 13 CPP","videos":["O1 - Object and Classes.mp4","O2 - Classes And Menberdata.mp4","O3 - Constructor.mp4","O4 AccessSpecifier.mp4","O5 Protected.mp4","O6 ParameterizedConstructor.mp4","O7 CopyConstructor.mp4"],"children":[]},{"title":"Unit 15 CPP","videos":["1-BinarySearchCPP ( Sketch ).mp4","2 -BinarySearch-IterMethod.mp4","2-Sorting(BubbleSort).mp4","3 -BS-Recursive-cpp.mp4","4 -LinearSearch - Sketch.mp4","5 -LinearSearchIterMethod ( Program ).mp4","6 - Jump Search ( Sketch ).mp4","7 - JumpSearch ( Program ).mp4"],"children":[]},{"title":"Unit 16 CPP","videos":["1-BubbleSort ( Sketch ).mp4","2-Sorting(BubbleSort).mp4","3-BubbleSort-2.mp4","4-InsertionSort ( Sketch ).mp4","5- InsertionSort ( Program ).mp4","6 - Selection Sort ( Sketch ).mp4","7 -SelectionSort Program.mp4"],"children":[]},{"title":"Unit 17 CPP Final Unit by ROM Robotics","videos":["CPP Lecture 1 Intro by ROM Robotics.mp4","CPP Lecture 2 Core by ROM Robotics.mp4","CPP Lecture 3 Functions by ROM Robotics.mp4","CPP Lecture 4 STL by ROM Robotics.mp4","CPP Lecture 5 IO and Class by ROM Robotics.mp4","CPP Lecture 6 Class by ROM Robotics.mp4","CPP Lecture 7 OO Design by ROM Robotics.mp4","CPP Lecture 8 Memory mgmt by ROM Robotics.mp4","CPP Lecture 9 Templates by ROM Robotics.mp4"],"children":[{"title":"CPP Lecture 10 Concurrency Programming","videos":["01_C++ Concurrency Programming.mp4","02_C++ Concurrency Programming thread, join, detach.mp4","03_Thread and function Object.mp4","04_Thread and Variadic var.mp4","05_sync_async.mp4","06_threads&data_raced.mp4","07_mutex.mp4","08_deadlock&mutex.mp4","09_unique_lock&try_lock.mp4","10_shared_scoped_locks.mp4","11_condition_variable.mp4","12_condition_notify.mp4","13_asynchronous_programming.mp4","14_future&async.mp4","15_future_package_task.mp4","16_future_promise.mp4","17_shared_future.mp4","18_atomic_operation.mp4","19_semaphore_vs_mutex.mp4","20_binary_semaphore.mp4"],"children":[]}]}]},{"title":"AMR 03 ROS2 Basic & Intermediate","videos":["01 ROS2 Humble installation.mp4","02 ROS2 Humble testing.mp4","03 ROS2 Humble Topic.mp4","04 ROS2 Humble Service.mp4","05 ROS2 Humble Action.mp4","06 ROS2 Humble Param.mp4","07 ROS2 Humble Creating pkg.mp4","08 ROS2 Humble Launch.mp4","09 install_ros_extension_for_vscode.mp4","10 vscode ros extension.mp4","11 Writing ROS2  Publisher CPP.mp4","12 Writing ROS2  Subscriber CPP.mp4","13 Debug ros node cpp.mp4","14 Creating custom msg srv.mp4","15 Using Custom msg.mp4","16 Interface and Node in same pkg.mp4","17 Writing ros2 Service Client CPP.mp4","18 Writing ros2 Service Server CPP.mp4","19 ros2 parameter cpp.mp4","20 ros2 doctor.mp4","21 ROS2 tf2 Introduction.mp4","22 ROS2 tf2 static transform publisher.mp4","23 ROS2 tf2 Broadcaster.mp4","24 ROS2 tf listener part 1.mp4","25 ROS2 tf listener Code explains.mp4","26 ROS2 tf testing listener.mp4","27 ROS2 tf2 listener launch.mp4","28 ROS2 tf2 adding fixed frame.mp4","29 ROS2 tf2 adding dynamic frame.mp4","30 ROS2 tf and time.mp4","31 ROS2 tf and time travel.mp4","32 ROS2 tf Quternions in ROS2.mp4","33 ROS2 URDF.mp4","34 ROS2 URDF intro.mp4","35 ROS2 URDF multiple links.mp4","36 ROS2 URDF visual tag.mp4","37 ROS2 URDF physical tag.mp4","38 ROS2 URDF xacro format.mp4","39 ROS2 Launch Introduction.mp4","40 ROS2 URDF How to launch urdf.mp4","41  ROS2 Creating rom2109_description package.mp4","42 ROS2 rom2109_description and Rviz2.mp4","43 ROS2 rom2109_description sdf format.mp4","44 ROS2 rom2109_description Gazebo Simulation.mp4","45 ROS2 Testing DOLLY robot.mp4","46 ROS2 Launch DOLLY robot.mp4","47 ROS2 Testing PUPPER robot.mp4","48 ROS2 Launch PUPPER robot.mp4","49 ROS2 Outro.mp4"],"children":[{"title":"unused","videos":["39 ROS2 Simulation Ignition Intro.mp4","40 ROS2 Simulation Ignition visualize lidar.mp4","41 ROS2 Simulation ignition topic.mp4","42 ROS2 SDF Basic.mp4","43 ROS2 SDF Adding fuel robot model to ign.mp4","44 ROS2 SDF Adding sensors plugins.mp4","45 ROS2 SDF Adding lidar sensor.mp4","46 ROS2 SDF ign launch.mp4","47 ROS2 SDF urdf to sdf.mp4"],"children":[]}]},{"title":"AMR 04 Building Autonomous Mobile Robot","videos":["50 ROS 1 robot state publisher.mp4","51 ROS 1 ros_control.mp4","52 ROS 1 ros_control.mp4","53 ros2_control ROSCON2022.mp4","54 ros2_control documentation.mp4","55 ros2 control explain.mp4","56 ros2 control for simulation part 1.mp4","57 ros2 control for simulation part 2.mp4","58 ros2 control for simulation part 3.mp4","59 ros2_control exam.mp4","60 black_donut_answer.mp4","61 dshape_answer.mp4","62 dshape_firmware.mp4","63 dshape pid control.mp4","64 ros2 control hw robot.mp4","65 ros2 control hw robot dshape tutorial.mp4","66 ros2 control hw robot black_donut exam.mp4","67 ros2_control connection Checking Hardware Robot.mp4","68 ros2_control Tuning Hardware Robot.mp4","69 how diffdrive_stm32 package works.mp4","70 Change package name.mp4","71 diff_drive_kinematics.mp4","72 Controllers.mp4","73 robot velocity to wheels velocity.mp4","74 encoder counts to position and velocity.mp4","75 wheel vel pos to robot vel pos fk.mp4","76 rt kernel အသုံးပြုခြင်း.mp4","77 Composable Node Introduction.mp4","78 ROSCON 2019 Composable Nodes Presentation.mp4","79 writing_composable_node.mp4","80 Lifecycle nodes Introduction.mp4","81 lifecycle testing.mp4","82 lifecycle code.mp4","83 lifecycle code.mp4","84 Checking Transform Frame.mp4","85 ROM2109 Hardware.mp4","86 rom2109 Robot Assembling.mp4","87 editing lidar frame.mp4","88 ROM2109 Hardware Serial and Encoder Check.mp4","89 rom2109 rom_diff_drive_controller.mp4","90 rom2109 rom_diff_drive_controller.mp4","91 rom2109_description pkg.mp4","92 rom_2109_description pkg hardware check.mp4","93 rom2109_controller pkg.mp4","94 rom2109_controller pkg communication check.mp4","95 rom2109_controller pkg hardware and wheel rotate check.mp4","96 rom2109 robot tunning.mp4","97 slam toolbox Introduction.mp4","98 slam toolbox package install.mp4","99 Robot Computer Setup.mp4","100 slam toolbox launch.mp4"],"children":[{"title":"85 Simulation","videos":["85 rom2109_description package.mp4","86 rom2109_gazebo package.mp4"],"children":[]}]}]}'::jsonb, true)
WHERE slug = 'robotics-developer' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":0,"declared_videos":0,"sections":[]}'::jsonb, true)
WHERE slug = 'robot-arm-kinematics-and-perception' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":87,"declared_videos":87,"sections":[{"title":"01_SOlidWroks","videos":["000_solidwork_installationn.mp4","001_Solidwork _basic_one.mp4","002_Solidwork_basic_two.mp4","003_Solidwork _basic_three.mp4","004_Solidwork _basic_four.mp4","005_Solidwork_basic_five.mp4","006_Solidwork_basic_six.mp4","007_Solidwork_basic_seven.mp4","008_Solidwork_basic_eight.mp4","009_Solidwork_basic_nine.mp4","010_Solidwork_basic_ten.mp4","011_Solidwork_basic_eleven.mp4","012_Solidwork_basic_twelve.mp4","013_Solidwork_basic_thirteen.mp4","014_Solidwork_basic_fourteen.mp4","015_Solidwork_basic_fifteen.mp4","016_Solidwork_basic_sixteen.mp4","017_Solidwork_basic_seventeen.mp4","018_Solidwork_basic_eighteen.mp4","019_Solidwork_basic_nineteen.mp4","020_solidwork_3D.mp4","021_solidwork_3D.mp4","022_solidwork_3D.mp4","023_solidwork_3D.mp4","025_solidwork_3D.mp4","026_solidwork_3D.mp4","028_assembly.mp4","029_solidwork_assembly.mp4","030_solidwork_assembly.mp4","031_solidwork_assembly.mp4","032_solidwork_assembly.mp4","033_solidwork_assembly.mp4","034_solidwork_assembly.mp4","035_solidwork_assembly.mp4","036_solidwork_assembly.mp4","037_solidwork_assembly.mp4","038_solidwork_assembly.mp4","039_solidwork_assembly.mp4","040_solidwork_assembly.mp4","041_solidwork_assembly.mp4","042_solidwork_assembly.mp4","043_mate_controller.mp4","044_mate_controller.mp4","045_mate_controller.mp4","046_solidwork_exercise.mp4","047_solidwork_exercise_1.mp4"],"children":[]},{"title":"02_Ros","videos":["001_ros.mp4","002_ros.mp4","003_ros_installation.mp4","004_ros_packages.avi","004_ros_workSpace___pkg.wmv","005_ros_publisher.mp4","006_ros_subscriber.mp4","007_ros_naming_space.wmv","008_ros_custom_message.wmv","009_Service_Intro.avi","010 Creating service.avi","011_ros_Gazebo_Introduction.mp4","012_Action_msg.avi","013_Action_server.avi","014_Action_client.avi","015_ros_URDF_Intro.mp4","016_ros_Launch.mp4"],"children":[]},{"title":"03_Mobile_Robt","videos":["017_URDF2_Mobile_Robot.mp4","018_URDF3_Mobile_Robot_export_urdf.wmv","019_URDF4_Mobile_Robot.mp4","020_ros_jointState_robotState_Publisher_Mobile_Robot.mp4","021_ros_ROS_Control.mp4","022_ros_ROS_Control2.wmv","023_ros_basic_Control_Mobile_Robot.mp4","024_ros_rosControl_simulation.mp4","025_ros_rosControl_MobileRobot.mp4","026_ros_Rqt_gui&&plot.mp4","026_ros_Rqt_gui_plot.mp4","027_ros_pid_position_control.mp4","028_ros_pid_velocity_control.mp4","029_ros_prismatic_joint.mp4","030_ros_kinematics_intro_1.mp4","031_ros_kinematics_intro_2.mp4","032_ros_rigid_body_rotation.mp4","033_homogeneous_transformation.mp4","034_mobile_robot_Kinematics_1.mp4","035_mobile_robot_kinematics_2.mp4","036_mobile_robot_kinematics_3.mp4","037_mobile_robot_kinematics_4.mp4","038_pid_action.mp4","039_clean_up_urdf.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'mobile-robot-design' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":20,"declared_videos":20,"sections":[{"title":"03_Robot_Arm","videos":["017_URDF2_Robot_Arm.mp4","018_URDF3_Robot_Arm.mp4","019_URDF4_Robot_Arm.mp4","020_ros_jointState_robotState_Publisher_RobotArm.mp4","023_ros_basic_Control_RobotArm.mp4","025_ros_basic_rosControl_RobotArm.mp4","034_forward_kinematics_arm.mp4","035_DH_rule.mp4","036_DH_2.mp4","037_DH_Robot_Arm_1.mp4","038_DH_Robot_Arm_2.mp4","039_InverseKinematcs.mp4","040_InverseKinematics_c=sqrt(px2+py2).mp4","041_6dof_creating_urdf_1.mp4","042_6dof_creating_urdf_2.wmv","043_6dof_creating_urdf_3.mp4","044_6dof_creating_urdf_4.mp4","045_DH___urdf.mp4","046_6dof_position_orientation.mp4","047_6dof_position_orientation_2.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'robot-arm-design' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":0,"declared_videos":0,"sections":[]}'::jsonb, true)
WHERE slug = 'ros2-robotics-programming' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":193,"declared_videos":193,"sections":[{"title":"Course videos","videos":["Embedded Linux Course.mp4"],"children":[]},{"title":"01 Linux Foundation","videos":[],"children":[{"title":"000 Introduction","videos":["01 Course_Introduction.mkv","02 UbuntuLinuxInstallingOnVritualBox.mp4","03 VirtualBoxSetting.mp4","04 File Structure.mp4"],"children":[]},{"title":"001 Basic CLI","videos":["01 Access the CLI.mp4","02 Access the CLI.mp4","03 Access the CLI.mp4","04 Basic Command.mp4","05 Basic Command.mp4"],"children":[]},{"title":"002 002 CLI file management","videos":["01 CLI File Management.mp4","02 CLI File Management.mp4","03 CLI File Management.mp4"],"children":[]},{"title":"003 Help","videos":["01Reading Help.mp4","02Reading Help.mp4"],"children":[]},{"title":"004 Text Editing","videos":["01 BasicVimTextEditor.mp4","02 BasicVimTextEditor.mp4","03 Output Redirecting.mp4","04 Output Redirecting.mp4"],"children":[]},{"title":"005 Local Users and Groups","videos":["01 Managing local users and groups.mp4","02 Managing local users and groups.mp4","03 Managing local users and groups.mp4","04 Managing local users and groups.mp4"],"children":[{"title":"06 Optional( Password Aging )","videos":["05Sudoer.mp4","06AgingControl.mp4","07AgingControl.mp4","08AgingControl.mp4","09AgingControl.mp4"],"children":[]}]},{"title":"006 File System Permission","videos":["01Permissions.mp4","02Permissions.mp4"],"children":[{"title":"03 Optional ( Special Permissions )","videos":["03Special Permissions.mp4","04Special Permissions.mp4","05Default Permissions.mp4"],"children":[]}]},{"title":"007 Process","videos":["01Process.avi","02Process Control.mp4","03Process Kill.mp4","04Process Kill.avi","05Monitoring.mp4","06Monitoring.mp4"],"children":[]},{"title":"008 Services and Daemon","videos":["01Control services and daemons.mp4","02Control services and daemons.mp4","03Control services and daemons.mp4"],"children":[]},{"title":"009 Open SSH","videos":["01ssh.mp4","02 ssh.mp4"],"children":[]},{"title":"010 Logs[Optional]","videos":["01 SystemLog(rsyslog).avi","02 journalLog.avi"],"children":[]},{"title":"011 Networking","videos":["01 Types Of Network Manager.mp4","02 Networking Commands .mp4","03 Deploy Network Configuration.mp4","04 Deploy Network Configuration.mp4","05 Name Resolution.mp4"],"children":[]},{"title":"012 Archiving","videos":["01tar.mp4","02 scp sftp rsync.mp4"],"children":[]},{"title":"013 Software Packages","videos":["01 Apt_Debian.mp4","02 Subscription.mp4","03 rpm.mp4","04 yum.mp4","05 Enable repo.mp4"],"children":[]},{"title":"014 Accessing Linux File System","videos":["01 Managing Links.mp4","02 Block Devices.mp4","03  Mount  umount Blocks Devices.mp4","04  Mount  umount Blocks Devices.mp4","05 Mount  umount Blocks Devices.mp4","06 Locate and Find.mp4","07 Find.mp4"],"children":[]},{"title":"015 Regular Expression","videos":["01UsingRegularExpressionWithGrep.mp4","02UsingRegularExpressionWithGrep.mp4","03UsingRegularExpressionWithGrep.mp4"],"children":[]},{"title":"016 Admin2 Editing Text with Vim","videos":["01 Vim command mode, extend mode, insert mode.avi","02 Vim cursor movement and replace text.avi","03 Vim delete copy paste.avi","04 Vim Visual mode, search,replace,undo-redo.avi"],"children":[]},{"title":"017 Admin2 Partation","videos":["01_Add_Virtual_HardDisk.mp4","02_fdisk.mp4","03_gdisk.mp4","04_permanent_mounting.mp4"],"children":[]},{"title":"018 Admin2 LVM","videos":["01_LVM Concepts.mp4","02_Create LV.mp4","03_Remove Volumes.mp4","04 LVM Exercise.mp4","05 LVM Extends.mp4","06_LVM Reduce.mp4"],"children":[]}]},{"title":"02 Embedded System Foundation","videos":[],"children":[{"title":"01 Embedded System Introduction","videos":["01 Embedded System Introduction.mkv"],"children":[]},{"title":"02 Embedded Software","videos":["02 Embedded Software.mkv"],"children":[]},{"title":"03 Embedded Hardware","videos":["03 Embedded Hardware.mkv"],"children":[]},{"title":"04 Embedded Linux Definition","videos":["04 Embedded Linux Definition.mp4"],"children":[]},{"title":"05 Micro Controllers","videos":["05 MicroControllers Intro.mp4","06 MCU Classification.mp4"],"children":[]}]},{"title":"03 Programming Basic & Build tools","videos":["30 C CPP Compilation Process.mp4","31 GNU Compilers in Linux.mp4","32 Hello world and objdump.mp4","33 GDB Introduction.mp4","34 Inspecting Variables.mp4","35 gdbtui.mp4","36 Makefile Introduction.mp4","37 Makefile pratical.mp4","38 CMAKE introduction.mp4","39 CMAKE include_directories.mp4","40 CMAKE set_message_if.mp4","41 CMAKE add_library.mp4","42 CMAKE variables.mp4","43 CMAKE config_file.mp4","44 CMAKE loop.mp4","45 CMAKE function_cache.mp4","46 CMAKE install.mp4","47 CMAKE file string execute_process.mp4","48 CMAKE find_package.mp4"],"children":[]},{"title":"04 Version Control System","videos":["01 Git Intro and how to commit.mp4","02 Git Ignore.mp4","03 Git Diff.mp4","04 Git push to remote.mp4","04 Git push to remote_for_del.mp4","05 Git Tag.mp4","06 Git Branch.mp4","07 Git merge.mp4","08 Git Rebase.mp4","09 Git and Protocols.mp4","10 Git Centralize vs Other workflows.mp4","11 Git for Private Small Team.mp4","12 Git for Private Managed Team.mp4","13 Git Public Fork.mkv","14 Git Public Email.mp4"],"children":[]},{"title":"05 Embedded Linux ( Traditional way )","videos":[],"children":[{"title":"01 Introduction","videos":[],"children":[{"title":"01 embedded_linux_motivation","videos":["01_embeddedLinux_motivation.mkv"],"children":[]},{"title":"02 embedded Linux definition and quick understanding","videos":["02 em lin definition and quick understanding.mkv"],"children":[]},{"title":"03 Types of embedded linux","videos":["03 types of em linux.mkv"],"children":[]}]},{"title":"02 boot sequence","videos":[],"children":[{"title":"01 Boot Sequence","videos":["01 boot sequence.mp4"],"children":[]},{"title":"02 raspberry pi boot sequence","videos":["02_Pi 4 boot process.mp4"],"children":[]},{"title":"03 Beaglebone black boot sequence","videos":["03_beaglebone black boot sequence.mp4"],"children":[]},{"title":"04 Full Boot Process","videos":["04 boot process more detail.mp4","05 boot process more detail ( Optional ).mp4"],"children":[]},{"title":"05 Prepare SD card","videos":["06 prepare SD card.mp4"],"children":[]}]},{"title":"03 QEMU","videos":["01 KVM QEMU installation.mp4","02 Ubuntu server on KVM.mp4"],"children":[]},{"title":"04 Toolchain","videos":["03 toolchain for beaglebone black.mp4","04 toolchain for Raspberrypi4.mp4","05 toolchain for QEMU.mp4"],"children":[{"title":"01 Toolchain Introduction","videos":["01_Toolchain.mov"],"children":[]},{"title":"02 toolchain for AVR","videos":["02 toolchain for AVR.mp4"],"children":[]}]},{"title":"05 Uboot","videos":["02 U-Boot for rpi4.mp4","03 Pi u-boot and Putty.mp4","04 essential of U-Boot.mp4","05 BareBox Introduction.mp4"],"children":[{"title":"01 uboot","videos":["01 U-Boot_for_qemu.mp4"],"children":[]}]},{"title":"06 Kernel","videos":["04 Building RPI linux kernel.mp4","05 Building linux kernel for QEMU arm.mp4"],"children":[{"title":"01 Choosing a linux kernel","videos":["01 Choosing a linux kernel.mkv"],"children":[]},{"title":"02 Configuring kernel","videos":["02 Configuring Linux Kernel.mp4"],"children":[]},{"title":"03 Building kernel","videos":["03 Building Linux Kernel.mp4"],"children":[]}]},{"title":"07 BusyBox","videos":["01 BusyBox Introduction.mp4","02 Building RPI File System.mp4","03 Building initramfs for RPI4.mp4","04 Booting RPI4.mkv","05 Qemu-x86.mp4"],"children":[]}]},{"title":"06 BuildRoot","videos":["01 BuildRoot Install.mp4","02 BuildRoot QuickStart.mp4","03 Buildroot Toolchains.mp4","04 BuildRoot Configuration(dev_and_init).mp4","05 BuildRoot Configuration(other_components).mp4","06 BuildRoot QEMU versatile.mp4","07 BuildRoot Usage 1.mp4","08 BuildRoot Usage 2.mp4","09 Custom Linux for PI4 using BR2.mp4"],"children":[]},{"title":"07 Yocto Project","videos":["01 Yocto Introduction.mkv","02 Yocto Core Components.mp4","03 Yocto hello world.mp4","04 Output ဖိုင်များကိုလေ့လာခြင်း.mp4","05 meta-raspberry pi ကိုလေ့လာခြင်း.mp4","06 SD card ကိုပြင်ဆင်ခြင်း.mp4","07 Copying System to SD card.mp4","08 Booting Yocto on RaspberryPi4.mp4","09 Understanding bitbake part 1.mp4","10 Understanding bitbake part 2.mp4","11 Understanding bitbake part 3.mp4","12 LocalConfiguration&IMAGE_INSTALL.mkv","13 custom_layer&basicVariable.mkv","14 meta-webserver.mkv","15 nginx-rpi4_64.mkv","16 nginx webservice loaded.mkv","17 initialized QT5 Layer with yocto.mkv","18 x11VNCisLoaded_meta-toolchain-qt5.mkv","19 infotainmentQt5AppLoading.mkv"],"children":[{"title":"BuildLogs","videos":["0001_boot2qt_nabieldBranch_failedwithQTEngineBuild.mkv","0002_Part01_QT5remotegdbsetupOnPi4_.mkv"],"children":[]}]},{"title":"09 Android System Programming","videos":[],"children":[{"title":"Chapter 2 Setting up the Development Environment","videos":["01 Introduction.mp4","02 Create AVD.mp4","03 prepare AOSP build envoronment and install repo.mp4","04 Initializing repo and downloading AOSP source tree.mp4"],"children":[]}]},{"title":"11 Hacking","videos":["01 Introduction to HW Hacking.mp4","02 Information Gathering.mp4","19 Information Gathering( Getting rootfs 1 from Encrypted fw ).mp4","20 Information Gathering( Getting rootfs 2 from Non-Encrypted fw ).mp4","21 to make video with nand dump firmware.mp4","21 ToMake Information Gathering( Getting rootfs 2 from dumped fw ).mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'embedded-linux' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":219,"declared_videos":219,"sections":[{"title":"00 Intro","videos":["01 Introduction.mp4"],"children":[]},{"title":"01 Keil Setup and Debugging tools","videos":["01 Keil Setup.mp4","02 software pack install.mp4","03 create new project file.mp4","04 Debugging state.mp4","05 Flash & SRAM Memory.mp4"],"children":[]},{"title":"02 Memory map","videos":["01 memory map.mp4","02 Boot Process[ Optional ].mp4"],"children":[]},{"title":"03 Bus interface","videos":["01 Bus Interface.mp4","02 Bus Interface.mp4","03 Bus Matrix.mp4"],"children":[]},{"title":"04 Clock","videos":["01 Clock Introduction.mp4","02 Understanding Clock.mp4","03 How to measure Clock.mp4","04 STM32F3 Discovery HSI SYSCLK measurement.mp4","05 Clock and Peripherals.mp4","06 clock example for GPIOA peripheral ( HAL Programming ).mp4","07 clock example for ADC peripheral ( Register Programming ) [ OPTIONAL ].mp4","08 HSE as SYSCLK [ OPTIONAL ].mp4","09 HSE as SYSCLK [ OPTIONAL ].mp4","10 PLL as SYSCLK [ OPTIONAL ].mp4","11 PLL as SYSCLK and Clock Output measured by Oscilloscope [ OPTIONAL ].mp4","12 PLL code explains [ OPTIONAL ].mp4","13 PLL as SYSCLK ( Register level explains ) [ OPTIONAL ].mp4"],"children":[]},{"title":"05 MCU Vector Table, Interrupt Design, NVIC, Interrupt Handling","videos":["01 Understanding MCU Vector Table.mp4","02 Understanding MCU Vector Table Pratical.mp4","03 Understanding MCU Vector Table.mp4","04 Understanding EXTI Interrupt Design Intro.mp4","05 Understanding EXTI Interrupt Design GPIO( HAL ).mp4","06 MCU Interrupt Pending Register.mp4","07 MCU Interrupt Pending Register.mp4","08 MCU Interrupt ( Register Level Program ) [ Optional ].mp4"],"children":[]},{"title":"06 General","videos":["01 Understanding MCU Specific header file.mp4","02 volatile part 1.mp4","03 volatile part 2.mp4","04 cubeIDE SWO printf.mp4","05 plot variables.mp4"],"children":[]},{"title":"07 GPIO","videos":[],"children":[{"title":"01 Output Input","videos":["01 GPIO pins and port.mp4","02 GPIO behind the scene.mp4","03 GPIO Input Mode high impedance state.mp4","04 GPIO Input Mode pull up pull down state.mp4","05 GPIO Output Mode open drain state.mp4","06 GPIO Output Mode push pull state.mp4","07 Optmizing IO power consumption.mp4","08 GPIO programming structure.mp4","09 GPIO MODER Register.mp4","10 GPIO Output mode and speed registers.mp4","11 GPIO Output mode pull up down registers.mp4","12 GPIO clock.mp4","13 GPIO alternate function.mp4","14 HAL vs LL vs Register Programming.mp4","15 Learn from Reference manual.mp4","16 STM32F3 GPIO output ( Register Programming ).mp4.mp4","17 STM32F3 GPIO output ( HAL ) demo.mp4.mp4","18 ST YouTube Channel.mp4","19 1 GPIO output ( F3 Discovery with CubeMX ).mp4","19 2 GPIO output ( F4 Discovery and No CubeMX ).mp4","20 1 GPIO input ( F3 Discovery with CubeMX ).mp4","20 2 GPIO input ( F4 Discovery with No CubeMX ).mp4"],"children":[]},{"title":"02 Input Interrupt","videos":["21 Exploring How peripherals interrupts the processor via NVIC.mp4","22 GPIO irq numbers.mp4","23 Vector table and IRQ handlers.mp4","24 EXTI Registers.mp4","25 GPIO Interrupt Testing F3 Discovery (with CubeMX).mp4","26 GPIO Interrupt ( F4 Discovery without CubeMX ).mp4","27 GPIO Interrupt ( F4 Discovery with Register Level ) [ Optional ].mp4"],"children":[]}]},{"title":"08 Timer","videos":[],"children":[{"title":"01 Counter Mode","videos":["01 Timer Intro.mp4","02 Timer Types.mp4","03 Timer Availability ( Application Note ).mp4","04 Timer Availability Summary.mp4","05 Basic Timer.mp4","06 Timer Calculation.mp4","07 Timer Upcount HAL ( CubeMX ).mp4","08 Timer Upcount HAL ( without CubeMX ) [ Optional ].mp4","09 Timer Registers ( Reference Manual Reading ).mp4","10 Timer Upcount Register Programming [ Optional ].mp4"],"children":[]},{"title":"02 Input Capture","videos":["01 Timer input Capture Inro.mp4","02 Timer input Capture How work.mp4","03 Timer input capture code init (with cubemx).mp4","04 Timer input capture code config (with cubemx).mp4","05 Timer input capture Live Class.mp4"],"children":[]},{"title":"03 Output Compare","videos":["01 output compare Intro.mp4","02 output compare Exe.mp4","03 output compare Exe (with Cubemx).mp4","04 output compare pulse calculation.mp4","05 Output Compare.mp4"],"children":[]},{"title":"04 PWM","videos":["01 PWM Intro.mp4","02 PWM HAL ( with CUBEMX).mp4","03 PWM loop ( with CUBEMX).mp4","04 PWM four channels ( with CUBEMX).mp4","05 PWM four channels LEDs.mp4"],"children":[]},{"title":"05 Encoder","videos":["01 Rotary Encoder.mp4"],"children":[]}]},{"title":"09 SPI","videos":["01 SPI Introduction.mp4","02 SPI is cheap.mp4","03 SPI Polarity and Phase.mp4","04 SPI modes.mp4","05 SPI tx rx.mp4","06 SPI rx Interrupt.mp4","07 Pratical.mp4","08 SPI Accelerometer using BSP Library Part 1.mp4","09 SPI Accelerometer using BSP Library Part 2.mp4","10 SPI oled.mp4","11 SPI OLED PRATICAL.mp4"],"children":[]},{"title":"10 UART","videos":["01 UART USART Introduction.mp4","02 UART frame format, baud rate, syn bit.mp4","03 UART Priority bit.mp4","04 UART checking block diagram.mp4","05 UART Communication.mp4","06 UART Interrupt.mp4","07 MIT App Inventor for Android.mp4","08 UART for bluetooth.mp4","09 UART BLUETOOTH PRATICAL.mp4"],"children":[]},{"title":"11 ADC","videos":["01 ADC Intro.mp4","02 ADC single conversion.mp4","03 single conv continuous mode.mp4","04 single conv continuous mode IT.mp4","05 multi conv continuous mode DMA.mp4","06 Robot Controller Battery ADC Trigger from Timer.mp4"],"children":[]},{"title":"12 DMA","videos":[],"children":[{"title":"01 Intro","videos":["01 DMA Intro.mp4","02 DMA ( Master and Slave communication ).mp4","03 DMA ( Masters , Slaves and Bus Matrix ).mp4","04 DMA ( Concurrent data transfer using ARM and DMA ).mp4"],"children":[]},{"title":"02 GPIO DMA","videos":["01 DMA ( Exercise - polling and interrupt ).mp4","02 DMA ( LED Toggling - polling part 1 ).mp4","03 DMA ( LED Toggling - polling part 2 ).mp4","04 DMA ( LED Toggling - polling PRATICAL ).mp4","05 DMA ( LED Toggling - interrupt part 1 ).mp4","06 DMA ( LED Toggling - interrupt part 2 ).mp4"],"children":[]},{"title":"03 DMA Block Diagram","videos":["01 Master and Slave ports of DMA.mp4","02 DMA Streams.mp4","03 DMA request mapping.mp4","04 DMA Arbiter.mp4","05 DMA Arbiter.mp4","06 FIFO.mp4"],"children":[]}]},{"title":"13 CAN","videos":[],"children":[{"title":"01 CAN Introduction","videos":["01 CAN Introduction.mp4","02 CAN Features.mp4","03 CAN Summary of Features.mp4","04 What is CAN Node.mp4","05 CAN Differential Signaling.mp4","06 CAN Dominant and Recessive Signal State.mp4"],"children":[]},{"title":"02 CAN frame formats","videos":["01 CAN message format.mp4","02 Standard CAN VS extended CAN.mp4","03 CAN RTR, Ack bit.mp4","04 ACK Summary.mp4","05 EOF, IFS and SOF.mp4","06 CAN Remote Frame.mp4","07 CAN bit wise arbitration.mp4"],"children":[]},{"title":"03 STM32 bxCAN","videos":["01 STM32F4 CAN Introduction.mp4","02 STM32 bxCAN block diagram.mp4","03 STM32 bxCAN self test modes.mp4","04_2 STM32 bxCAN tx rx remap (  cubeMX  ).mp4","04 STM32 bxCAN bit timing project HAL (  cubeMX  ).mp4","05 STM32 bxCAN bit timing calculation HAL (  cubeMX  ).mp4","06 STM32 bxCAN loop back Init function HAL ( cubeMX ).mp4","07 STM32 bxCAN TX path.mp4","08 STM32 bxCAN loop back Mode TX function.mp4","09 STM32 bxCAN understanding operating modes.mp4","10_2 STM32 bxCAN MspInit function.mp4","10 STM32 bxCAN MspInit function.mp4","11 STM32 bxCAN loopback connection details.mp4","12 STM32 bxCAN loop back mode  Testing and Protocol decoding Pratical.mp4","13 STM32 bxCAN RX block diagram and acceptance filters.mp4"],"children":[]},{"title":"04 STM32 bxCAN Frame filtering","videos":["01 STM32 bxCAN Understanding bxCAN acceptance filtering.mp4","02 STM32 bxCAN filtering data structures.mp4","03 STM32 bxCAN loop back mode  Coding RX function.mp4","04 STM32 bxCAN filter config implementation tx rx.mp4"],"children":[]},{"title":"05 STM32 bxCAN interrupts","videos":["01 STM32 bxCAN Understanding Interrupt requests (IRQs).mp4","02 STM32 bxCAN Interrupt HAL part 1.mp4","03 STM32 bxCAN Interrupt HAL part 2.mp4","04 STM32 bxCAN Interrupt Pratical.mp4"],"children":[]},{"title":"06 STM32 bxCAN normal mode","videos":["01 bxCAN Normal mode Intro.mp4","02 bxCAN Normal mode Exercise Introduction.mp4","03 bxCAN Normal mode project setup ( CubeMX HAL ).mp4","04 bxCAN Normal mode CAN Code copy paste  ( HAL ).mp4","05 bxCAN Normal mode gpio code explain  ( HAL ).mp4","06 bxCAN Normal mode TX ( HAL ).mp4","07 bxCAN Normal mode TX check with Logic Analyzer.mp4","08 bxCAN Normal mode TX RX ACK or NACK.mp4","09 bxCAN Normal mode data frame tx rx (with pratical).mp4"],"children":[{"title":"RAW","videos":["09 bxCAN Normal mode RX Implementation ( HAL ).mp4","10 bxCAN Normal mode functions Implementation ( HAL ).mp4","11 bxCAN Normal Mode 4 seconds timer Implementation ( HAL ).mp4","12 Exercise  CAN Normal Node Testing- Part-11.mp4","13 bxCAN Acceptance Filtering ( HAL ).mp4"],"children":[]}]}]},{"title":"14 USB","videos":["01 USB Create Project.mp4","02 USB Transmit.mp4","03 USB Transmit.mp4","04 USB TX RX.mp4"],"children":[]},{"title":"15 IMU","videos":[],"children":[{"title":"01 IMU basic","videos":["01 cubeIDE SWO printf.mp4","02 plot variables.mp4","03 SPI theory.mp4","04 spi configuration for mpu9250 and icm20948.mp4","05 spi imu 9250 whoami.mp4","06 spi icm20948 whoami.mp4","07 register bank selection for icm20948.mp4","08_1 LIibrary copying ( Optional ).mp4","08_2  Library copying icm20948 ( Optional ).mp4","09 spi mpu gyro range.mp4","10 spi mpu accelero range.mp4","11 spi mpu9250 library  explanation.mp4","12 spi mpu9250 library create example  project.mp4","13 spi2 mpu9250 custom lib code part 1.mp4","14 spi2 mpu9250 custom lib code part 2.mp4","15 spi mpu magnetometer Introduction.mp4","16 mpu9250 magnetometer Initialization.mp4","17 mpu9250 magnetometer Initialization.mp4","18 Reading data from mpu9250 magnetometer.mp4"],"children":[]},{"title":"02 IMU data bias removal, normalization and scaling","videos":["19 mpu 9250 remove gyro bias.mp4","20 mpu 9250 gyro calibrate.mp4","21 mpu 9250 magneto bias introduction.mp4","22 timer.mp4","23 magnetometer bias rmoval.mp4","24 Normalization and Scaling of IMU data.mp4","25 ARM MATH library installation.mp4","26 Library Integration.mp4","27 Notion of Frames ( Unperfect ).mp4"],"children":[]}]},{"title":"80 Developer Guide","videos":[],"children":[{"title":"HAL Video Explains","videos":["01 FW TIM9.mp4","10 FW TIM9 GPIO.mp4"],"children":[]},{"title":"Register Level Video Explains","videos":["01_developer_course_gpio_exti.mp4"],"children":[]}]}]}'::jsonb, true)
WHERE slug = 'embedded-controller-stm32' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":147,"declared_videos":147,"sections":[{"title":"Unit 1 C","videos":["1 - CodeBlock Installation Error.mp4","1- Mobile C install.mp4","2 - (For Computer) Install and Start Programming.mp4","2-Hello world.mp4","4-lesson Scanf-1.mp4","5-lesson Variableint-1.mp4","6-arithmetic Operator-1.mp4","7-lessonr Operator-1.mp4","8-lessonconif E-1.mp4","9-lesson Switch-1.mp4","10-lessonforloop-1.mp4"],"children":[]},{"title":"Unit 2 C","videos":["11-lessonwhileloop-1.mp4","12-lessondowhile-1.mp4","13 -G-lottery I.mp4","14 -G-lottery II.mp4","15 - G-lottery III.mp4","16 -G-lottery IV.mp4","17-G-lottery V.mp4","18 - Function Part I.mp4","19 - Function2-1.mp4","20 - Function3-1.mp4"],"children":[]},{"title":"Unit 3 C","videos":["21 - rand().mp4","22 - randCounting.mp4","23-sranddescription-1.mp4","24-srandegprogram-1.mp4","25-srandfixgame-1.mp4","26 - Enumeration Part I-1.mp4","27 - Enumeration Part Ii-1.mp4","28 - Global And Local-1.mp4","29- Actual And Formal-1.mp4","30 - Auto Storage Class-1.mp4"],"children":[]},{"title":"Unit 4 C","videos":["31 - Extern Storage Class.mp4","32 - Static Storage Class-1.mp4","33 - Register Storage Class-1.mp4","34 - Register Clock()-1.mp4","35 - Recursion.mp4","36 - RecursiveFunction.mp4","37 - Find Fact Iterativemethod.mp4"],"children":[]},{"title":"Unit 5 C","videos":["1 array part I.mp4","2 Array Part Ii Accessing Data-1.mp4","3 Array Part Iii Insert Data Scanf-1.mp4","4 Array Part IV frequency.mp4","5 Array Part V Pass Fun-1.mp4","6 Array P VI Largest.mp4","7 Array P Vii Largest Data-1.mp4"],"children":[]},{"title":"Unit 6 C","videos":["1 Char array 1.mp4","2 array Part II accessing data.mp4","3 - Char Check Alphabet-1.mp4","4 - Char Aeiou Amz Assigment-1.mp4"],"children":[]},{"title":"Unit 7 C","videos":["1 Conversion Bin To Dec.mp4","2 Conversion bin to Hexa.mp4","3 Binary To Hexa PartII.mp4","4 Binary To Octal Part 4.mp4","5 Decimal To Binary.mp4","6 Hexa To Binary Final.mp4"],"children":[]},{"title":"Unit 8 C","videos":["1 pointer.mp4","2 Pointers.mp4","3pointerArray.mp4","4 PointerArrayAddress.mp4","5 PointerCharArray.mp4","6 PointerArithmetic.mp4","7 PassByReference.mp4","8 SwapUsingPointer.mp4","9 FunctionReturnPointerVar.mp4","10 SizeofPointer.mp4","11 ArithmeticMemoryAddress.mp4","12 TypeCastingInPointer.mp4","13 LittleEndianAndBigEndian.mp4","14 ArrayTreatedAsPointer.mp4"],"children":[]},{"title":"Unit 9 C","videos":["1 Structure.mp4","2 StructPointer.mp4","3 StructManyData.mp4"],"children":[]},{"title":"Unit 10 C","videos":["1 DMAConcept.mp4","2 Malloc.mp4","3 Calloc.mp4","4 realloc.mp4","5 Dynamic Array.mp4"],"children":[]},{"title":"Unit 11  C","videos":["1 FileHandlingMechanism.mp4","2 FileHandlingMode.mp4","3 FileWchar.mp4","4 FputsAndFprintf.mp4","5 File Reading with Fgetc.mp4","6 FileReadingWithFgets.mp4","7 File Reading With Fscanf.mp4","8 FEOF.mp4"],"children":[]},{"title":"Unit 12 CPP","videos":["0 - CorCPP.mp4","2 - Uses and Application of Cpp.mp4","3 - Ide And First Program.mp4","4 - Introudue to Variable.mp4","5 - Varialbe Program.mp4","6 - Cin.mp4","7 - Using Operator.mp4","8 - Rule Of Operator Precedence.mp4","9 - Int Data Type.mp4","10 - Char And Stirng.mp4","11 - Const And Area,exam.mp4"],"children":[]},{"title":"Unit 13 CPP","videos":["O1 - Object and Classes.mp4","O2 - Classes And Menberdata.mp4","O3 - Constructor.mp4","O4 AccessSpecifier.mp4","O5 Protected.mp4","O6 ParameterizedConstructor.mp4","O7 CopyConstructor.mp4"],"children":[]},{"title":"Unit 15 CPP","videos":["1-BinarySearchCPP ( Sketch ).mp4","2 -BinarySearch-IterMethod.mp4","2-Sorting(BubbleSort).mp4","3 -BS-Recursive-cpp.mp4","4 -LinearSearch - Sketch.mp4","5 -LinearSearchIterMethod ( Program ).mp4","6 - Jump Search ( Sketch ).mp4","7 - JumpSearch ( Program ).mp4"],"children":[]},{"title":"Unit 16 CPP","videos":["1-BubbleSort ( Sketch ).mp4","2-Sorting(BubbleSort).mp4","3-BubbleSort-2.mp4","4-InsertionSort ( Sketch ).mp4","5- InsertionSort ( Program ).mp4","6 - Selection Sort ( Sketch ).mp4","7 -SelectionSort Program.mp4"],"children":[]},{"title":"Unit 17 CPP Final Unit by ROM Robotics","videos":["CPP Lecture 1 Intro by ROM Robotics.mp4","CPP Lecture 2 Core by ROM Robotics.mp4","CPP Lecture 3 Functions by ROM Robotics.mp4","CPP Lecture 4 STL by ROM Robotics.mp4","CPP Lecture 5 IO and Class by ROM Robotics.mp4","CPP Lecture 6 Class by ROM Robotics.mp4","CPP Lecture 7 OO Design by ROM Robotics.mp4","CPP Lecture 8 Memory mgmt by ROM Robotics.mp4","CPP Lecture 9 Templates by ROM Robotics.mp4"],"children":[{"title":"CPP Lecture 10 Concurrency Programming","videos":["01 C++ Concurrency Programming.mp4","02 C++ Concurrency Programming thread, join, detach.mp4","03 Thread and function Object.mp4","04 Thread and Variadic var.mp4","05_sync_async.mp4","06_threads&data_raced.mp4","07_mutex.mp4","08_deadlock&mutex.mp4","09_unique_lock&try_lock.mp4","10_shared_scoped_locks.mp4","11_condition_variable.mp4","12_condition_notify.mp4","13_asynchronous_programming.mp4","14_future&async.mp4","15_future_package_task.mp4","16_future_promise.mp4","17_shared_future.mp4","18_atomic_operation.mp4","19_semaphore_vs_mutex.mp4","20_binary_semaphore.mp4"],"children":[]}]}]}'::jsonb, true)
WHERE slug = 'cpp-for-ai-and-robotics' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":145,"declared_videos":145,"sections":[{"title":"Part I Linux Administration","videos":[],"children":[{"title":"Chapter00_Install_CentOS","videos":["01_Install CentOS8 in VBOX.mp4","01 Course_Introduction.mkv","02 UbuntuLinuxInstallingOnVritualBox.mp4","03 VirtualBoxSetting.mp4","04 File Structure.mp4"],"children":[]},{"title":"Chapter01_ What is the command line in linux","videos":["Ch1_01 (What is Shell?).mp4","Ch1_02 (Working with Commands).mp4","Ch1_03 (working with commands) .mp4","Ch1_04 (Working with Commands ).mp4"],"children":[]},{"title":"Chapter02_Managing files and directory from Command Line","videos":["Ch2_01 (File System Hierarchy ).mp4","Ch2_02 (Creating File And Directory).mp4","Ch2_03 (Manage Directory And File).mp4","Ch2_04 ( Removing File And Directory ) .mp4","Ch02_05_CopyMove.mp4"],"children":[]},{"title":"Chapter03_Getting Help and Manual for Command Line Usage","videos":["Ch3_01 (Getting Help and Manual for Command Line Usage).mp4"],"children":[]},{"title":"Chapter04_Standard Channel & VIM","videos":["Ch4_01 (Standard Input ).mp4","Ch4_02 (pip, tee standard output,error).mp4","Ch4_03 Vim Text Editor.mp4"],"children":[]},{"title":"Chapter05_User And Group Managements","videos":["Ch5_01_Types Of Linux Users.mp4","Ch5_02_Creating User and group.mp4","Ch5_03 Managing Users And Groups.mp4","Ch5_04_Encrypted Password For Uers.mp4","Ch5_05_Sudoers And Custom Sudo.mp4","Ch5_06_The Age of Users.mp4","Ch5_07_Manage The Age of Users.mp4"],"children":[]},{"title":"Chapter06_ Linux File System Permissions","videos":["Ch6_01_How works Linux Permissions.mp4","Ch6_02_Set Permissions.mp4","Ch6_03_Manage File and Directory Owner.mp4","Ch6_04Manage File and Directory Owner.mp4","Ch6_05_Special & Defaults Permssions.mp4","Ch6_06_Special & Defaults Permssions.mp4"],"children":[]},{"title":"Chapter07_ Monitoring and Managing Linux Process","videos":["Ch7_01_What is Linux Process?.mp4","Ch7_02_Controlling Process.mp4","Ch7_03_Killing Process.mp4","Ch7_04_Killing Process.mp4","Ch7_05_Process Monitoring.mp4"],"children":[]},{"title":"Chapter08_Controlling services and daemons (init, systemd)","videos":["Ch8_01_Types Of Services.mp4","Ch8_02_Controlling Services and Daemon.mp4","Ch8_03_Controlling Services and Daemon.mp4","Ch8_04_Controlling Services and Daemon.mp4"],"children":[]},{"title":"Chapter09_Configuring and Security OpenSSH services","videos":["Ch9_01_SSH (Secure Shell Login).mp4","Ch9_02_SSH Authentication.mp4","Ch9_03_Secure SSH Configuration.mp4"],"children":[]},{"title":"Chapter10_Analyzing and Storing Logs","videos":["Ch10_01_Log Management.mp4","Ch10_02_Rsyslog.mp4","Ch10_03_Creating  Custom Log File.mp4","Ch10_04_Journal Log.mp4"],"children":[]},{"title":"Chapter11_Managing Linux Networking","videos":["Ch11_01_Types Of Network Manager.mp4","Ch11_02_Networking Commands .mp4","Ch11_03 Deploy Network Configuration.mp4","Ch11_04 Deploy Network Configuration.mp4","Ch11_05 Name Resolution.mp4"],"children":[]},{"title":"Chapter12_ Archiving and copying files between systems","videos":["Ch12_01 (scp, sftp, rsync).mp4","Ch12_02 (scp, sftp, rsync).mp4"],"children":[]},{"title":"Chapter13_ Installing and updating software packages","videos":["Ch13_01 Red Hat.mp4","Ch13_02 Managing Repository in Linux.mp4","Ch13_03 Yum .mp4","Ch13_04 Yum.mp4","Ch13_05 rpm.mp4"],"children":[]},{"title":"Chapter14_ Accessing Linux File System","videos":["Ch14_01 Managing Links.mp4","Ch14_02 Block Devices.mp4","Ch14_03_ Mount  umount Blocks Devices.mp4","Ch14_04_ Mount  umount Blocks Devices.mp4","Ch14_05 Mount  umount Blocks Devices.mp4","Ch14_06 Locate and Find.mp4","Ch14_07 Find.mp4"],"children":[]},{"title":"Chapter15_ Using regular expressions and grep command","videos":["Ch15_01 Using regular expressions and grep command.mp4","Ch15_02 Using regular expressions and grep command.mp4","Ch15_03 Using regular expressions and grep command.mp4"],"children":[]},{"title":"Chapter16_Advanced Using with VIM text editor","videos":["Ch16_01 Advanced Using with VIM text editor.mp4","Ch16_02 Advanced Using with VIM text editor.mp4","Ch16_03 Advanced Using with VIM text editor.mp4","Ch16_04 Advanced Using with VIM text editor.mp4"],"children":[]},{"title":"Chapter17 Scheduling Recurring JOb","videos":["AT.mp4","Cron1.mp4","Cron2.mp4","Cron.mp4"],"children":[]},{"title":"Chapter18 Managing Priority Of Linux Process","videos":["Ch18_01.mp4","Ch18_02.mp4"],"children":[]},{"title":"Chapter19 ACLs","videos":["01_4ACls1.mp4","02_ACLs (Set Permissions).mp4","03_ACLs (Defaults, Recursive).mp4","04_ACLs mask, remove.mp4","05_ACL (X).mp4"],"children":[]},{"title":"Chapter20 SELinux","videos":["01 3modes.mp4","02 Chcon.mp4","03_WebServer.mp4","04_permanent change.mp4","05 boolean control.mp4"],"children":[]},{"title":"Chapter21 Disks,Partition,And File System","videos":["01_Add_Virtual_HardDisk.mp4","02_fdisk.mp4","02_gdisk.mp4","03_permanent_mounting.mp4"],"children":[]},{"title":"Chapter22 Logical Volume Managements","videos":["Ch22_01_LVM Concepts.mp4","Ch22_02_Create LV.mp4","Ch22_03_Remove Volumes.mp4","Ch22_04 LVM Exercise.mp4","Ch22_05 LVM Extends.mp4","Ch22_06_LVM Reduce.mp4"],"children":[]},{"title":"Chapter23_Limiting Network Communication Firewalld","videos":["Ch23_01_Firewall-config.mp4","Ch23_02_Firewall_Rule_Basic.mp4","Ch23_03_Firewall_rules.mp4","Ch23_04_Firewall-icmp-packet-block.mp4"],"children":[]},{"title":"Chapter24 Network File Sharing (NFS)","videos":["Ch24_01_NFS_server_setup.mp4","Ch24_02_NFS_Client_Setup.mp4","Ch24_03_autofs.mp4"],"children":[]},{"title":"Chapter25_Samba_Server","videos":["Ch25_01_Samba Server Setup.mp4","Ch25_02_Runtime_Mount SMB.mp4","Ch25_03_SMB_permanent_autofs.mp4","Ch25_04_samba_with_gui.mp4"],"children":[]},{"title":"Chapter26_Controlling & ToubleshootingBoot Process","videos":["Ch26_01_Boot Process Concepts.mp4","Ch26_02_Target.mp4","Ch26_03_Kernel Update.mp4","Ch26_04_RootpasswordBreak.mp4","Ch26_05_Emergency_Target.mp4"],"children":[]},{"title":"Chapter27_Vsftpd","videos":["Ch27_01_vsftpd_server_config.mp4","Ch27_02_Vsftpd_Client_anonymous.mp4","Ch27_03_vsftpd_write_access_anonymous.mp4","Ch27_04_ftpuser_access.mp4","Ch27_05_filezilla.mp4"],"children":[]}]},{"title":"Part II Linux Security","videos":[],"children":[{"title":"Account Security","videos":["AccountSecurity02.mp4","AccountSecuriy 01.mp4","CustomSudoer.mp4","General.mp4"],"children":[]},{"title":"File Security","videos":["FileAttributes.mp4"],"children":[]},{"title":"Network Security","videos":["IPtables_Commands_01.mp4","IPtables_Commands_02.mp4","IPtables_Commands_03.mp4","IPtables_Commands_04.mp4","IPtables_Concept.mp4","NetCat_01.mp4","NetCat_02.mp4","NetworkSecurityConcept.mp4","SecuringSSH01.mp4","SecuringSSH02.mp4","SSHPort.mp4","TCPWrapper01.mp4","TCPWrapper02.mp4","UFW(firewall).mp4"],"children":[]},{"title":"Physical Security","videos":["Disable-Ctrl-alt-del.mp4","LUKS01.mp4","LUKS02.mp4","PassBreakCent6Server-2020-08-06_13.28.35.mp4","PassBreakCent7Server-2020-08-07_19.52.04.mp4","PassBreakUbuntuServer-2020-08-05_22.46.14.mp4"],"children":[]}]}]}'::jsonb, true)
WHERE slug = 'linux-system-administration' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":47,"declared_videos":47,"sections":[{"title":"Advanced Embedded Linux Online Course","videos":["01 Course_Introduction.mkv","02 UbuntuLinuxInstallingOnVritualBox.mp4","03 VirtualBoxSetting.mp4","04 File Structure.mp4"],"children":[]},{"title":"Chapter 1 Accessing the CLI","videos":["01 Access the CLI.mp4","02 Access the CLI(1).mp4","02 Access the CLI.mp4","03 Access the CLI(1).mp4","03 Access the CLI.mp4","04 Basic Command(1).mp4","04 Basic Command.mp4","05 Basic Command(1).mp4","05 Basic Command.mp4"],"children":[]},{"title":"Chapter 2 Managin File from CLI","videos":["01 CLI File Management.mp4","02 CLI File Management.mp4","03 CLI File Management.mp4"],"children":[]},{"title":"Chapter 3 Using man Command in Linux","videos":["01Reading Help.mp4","02Reading Help.mp4"],"children":[]},{"title":"Chapter 4 Creating, Viewing and Editing Text File","videos":["01 BasicVimTextEditor.mp4","02 BasicVimTextEditor.mp4","03 Output Redirecting.mp4","04 Output Redirecting.mp4"],"children":[]},{"title":"Chapter 5 Linux Users and Groups","videos":["01 Managing local users and groups.mp4","02 Managing local users and groups.mp4","03 Managing local users and groups.mp4","04 Managing local users and groups.mp4"],"children":[]},{"title":"Chapter 5 Password Aging","videos":["05Sudoer.mp4","06AgingControl.mp4","07AgingControl.mp4","08AgingControl.mp4","09AgingControl.mp4"],"children":[]},{"title":"Chapter 6 File Permission","videos":["01Permissions.mp4","02Permissions.mp4"],"children":[]},{"title":"Chapter 6 Special Permission","videos":["03Special Permissions.mp4","04Special Permissions.mp4","05Default Permissions.mp4"],"children":[]},{"title":"Chapter 7 Linux Process","videos":["01Process.avi","02Process Control.mp4","03Process Kill.mp4","04Process Kill.avi","05Monitoring.mp4","06Monitoring.mp4"],"children":[]},{"title":"Chapter 8 Linux Services and Daemons","videos":["01Control services and daemons.mp4","02Control services and daemons.mp4","03Control services and daemons.mp4"],"children":[]},{"title":"Chapter 9 SSH","videos":["01ssh.mp4","02 ssh.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'linux-for-ai-and-robotics' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":12,"declared_videos":12,"sections":[{"title":"RAW","videos":[],"children":[{"title":"RTOS","videos":["01_Recording_Setup.mkv","02_WarmingUp.mkv","03_What_RTOS.mkv","04_Basic_RTOS.mkv","05_EyeRelax.mkv","05_MM_RTOS.mkv","06_Intermediate.mkv","07_chillout.mkv","08_ISR_Safe.mkv","09_th_State_HOOK.mkv","10_Scheduling.mkv","11_queue.mkv"],"children":[]}]}]}'::jsonb, true)
WHERE slug = 'real-time-operating-systems' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":0,"declared_videos":0,"sections":[]}'::jsonb, true)
WHERE slug = 'open-source-developer' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":0,"declared_videos":0,"sections":[]}'::jsonb, true)
WHERE slug = 'basic-electronics-and-circuit-design' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":41,"declared_videos":41,"sections":[{"title":"Course videos","videos":["inteview.mp4"],"children":[]},{"title":"AdvertiseVideos","videos":["road_follow_ok.mp4","ur5_gesture_test.mp4","ur5_yolo.mp4"],"children":[]},{"title":"HomeDirကနေပြန်ရွှေ့ခြင်း","videos":["Drone Course 01 PX4 Setup.mp4","Drone Course 02 Install qground control station for Ubuntu.mp4","Drone Course 03 Simulator or Hardware.mp4","Drone Course 04 Connecting with ROS 2 Humble.mp4","Drone Course 07 Development _ Getting Started _ First Application.mp4","Drone Course 08 Development _ Getting Started _ First Application Code.mp4","Drone Course 09 Development _ Getting Started _ Subscriber explain.mp4","Drone Course 11 Development _ Getting Started _ Publisher explain.mp4","Drone Course 13 Development _ Getting Started _ Application Module Template.mp4","Drone Course 15 Development _ Concepts _ PX4 Architecture.mp4","Drone Course 16 Development _ Concepts _ PX4 Architecture Overview.mp4","Drone Course xx Development _ Middleware _ uORB Messaging.mp4"],"children":[]},{"title":"Module 1 PX4","videos":["Drone Course 01 PX4 Setup.mp4","Drone Course 02 Install qground control station for Ubuntu.mp4","Drone Course 03 Simulator or Hardware.mp4","Drone Course 04 Connecting with ROS 2 Humble.mp4","Drone Course 05 QGCS Setting.mp4","Drone Course 06 QGCS Flight Mode.mp4","Drone Course 07 Development _ Getting Started _ First Application.mp4","Drone Course 08 Development _ Getting Started _ First Application Code.mp4","Drone Course 09 Development _ Getting Started _ Subscriber explain.mp4","Drone Course 10 Development _ Getting Started _ Subscriber Code.mp4","Drone Course 11 Development _ Getting Started _ Publisher explain.mp4","Drone Course 12 Development _ Getting Started _ Publisher Code.mp4","Drone Course 13 Development _ Getting Started _ Application Module Template.mp4","Drone Course 15 Development _ Concepts _ PX4 Architecture.mp4","Drone Course 16 Development _ Concepts _ PX4 Architecture Overview.mp4","Drone Course x0 Development _ Middleware _ uORB Messaging.mp4","Drone Course x1 uORB Messaging Testing.mp4"],"children":[]},{"title":"Module 2 PX4-ROS2","videos":["Drone Course 01 ROS2 Velocity Control.mp4","Drone Course 02 ROS2 Custom Mode and Position Control.mp4","Drone Course 03 ROS2 Custom Mode and Position Control with Visualizer.mp4","Drone Course 04 ROS2 px4_ros2_interface_lib.mp4","Drone Course 05 ROS2 PX4 Custom Offboard Mode.mp4","Drone Course 06 ROS2 PX4 Custom Offboard Mode FSM Landing not OK.mp4","Drone Course 07 ROS2 PX4 Custom Offboard Mode Executor FSM Takeoff Landing OK.mp4","Drone Course 08 Master Degree Paper Part 1.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'px4-drone' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":0,"declared_videos":0,"sections":[]}'::jsonb, true)
WHERE slug = 'digital-signal-processing' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":75,"declared_videos":75,"sections":[{"title":"Course videos","videos":["Day 01 AI Course( Basic ).mp4","Day 02 AI Course ( Eigen ).mp4","Day 03 AI Course ( Linear Algebra ).mp4","Day 04 AI Course ( Calculus ).mp4","Day 05 AI Course ( Decision tree and Essemble method ).mp4","Day 06 AI Course ( Liner and logistic Regression, Perceptron, train and test ).mp4","Day 07 AI Course ( SVM ).mp4","Day 08  AI Course ( Naive Bayes ).mp4","Day 09  1 AI Course ( Model selection and other methods ).mp4","Day 09  2 AI Course ( ANN ).mp4","Day 09  3 AI Course ( ANN ).mp4","Day 10 1 AI Course ( Backpropagation, NN Training ).mp4","Day 10 2 AI Course ( Improving NN ).mp4","Day 10 3 AI Course ( Install geforce 3060 cuda 12 ).mp4","Day 10 4 AI Course PyTorch Indroduction.mp4","Day 10 5 Intro to Tensor.mp4","Day 10 6 Getting Start with Pytorch.mp4","Day 10 7 Building Model with forward pass.mp4","Day 10 8 Training Neural Network.mp4","Day 10 9 Classifying Clothing Images ( your project ).mp4","Day 10 10  Validation.mp4","Day 10 11 Saving and Loading Models.mp4","Day 10 12 How to Create Classifier.mp4","Day 10 13 Transfer Learning.mp4","Day 11 AI Course CNN.mp4","Day 12 01 AI Course CNN ( Transfer Learning with Matlab ).mp4","Day 12 02 AI Course CNN ( 01 Plant Diseases Classification ).mp4","Day 12 02 AI Course CNN ( 02 Plant Diseases Classification ).mp4","Day 12 02 AI Course CNN ( 03 Plant Diseases Classification ).mp4","Day 12 02 AI Course CNN ( 04 Resnet50 Transfer Learning ).mp4","Day 12 02 AI Course CNN ( 05 Face Emotion Recognition Classification).mp4","Day 12 02 AI Course CNN (06 Face Emotion Recognition Classification).mp4","Day 12 03 AI Course CNN ( Object Localization ).mp4","Day 12 04 AI Course CNN ( 01 yolo implementation ).mp4","Day 12 04 AI Course CNN ( 02 yolo implementation ).mp4","Day 12 04 AI Course CNN ( 03 yolo implementation ).mp4","Day 12 04 AI Course CNN ( 04 yolo implementation ).mp4","Day 12 04 AI Course CNN ( 05 yolo implementation ).mp4","Day 12 04 AI Course CNN ( 06 yolo implementation ).mp4","Day 12 05 AI Course CNN ( 01 yolo analysis ).mp4","Day 12 05 AI Course CNN ( 02 yolo analysis ).mp4","Day 12 05 AI Course CNN ( 03 yolo analysis ).mp4","Day 13 01 AI Course CNN ( facerecognition ).mp4","Day 13 02 AI Course CNN ( face recognize code Answer by KST ).mp4","Day 14 01 AI Course RNN.mp4","Day 14 02 AI Course RNN (  language model, sequence generation and vanishing gradients ).mp4","Day 15 - 01 Generative LLMs Project Life Cycle.mp4","Day 15 - 02 Generative LLMs Inference.mp4","Day 15 - 03 Full-FineTuning & PEFT Introduction.mp4","Day 15 - 04 RL Fine Tuning For Human_Feedback.mp4","Day 15 - 05 Introduction To NLP.mp4","Day 15 - 06 NLP Terms.mp4","Day 15 - 07 NLP Lab Preparation.mp4","Day 15 - 08 Why Transformer Important in NLPs.mp4","Day 15 - 09 BERT Encoder Transformer Architecture.mp4","Day 15 - 10 BERT Encoder Model Structure.mp4","Day 15 - 11 Type of Attention Mechanism.mp4","Day 15 - 12 BERT Encoder Only Model Full Fine Tuning - Usage.mp4","Day 15 - 13 Preparation For Decoder Model Analysis.mp4","Day 15 - 14 Decoder Model analysis.mp4","Day 15 - 15 Llama 3-2-1B Decoder Model Usage.mp4","Day 15 - 99 Video ဖန်တီးရန်ကျန် (SeqToSeqထည့်ရန်).mp4","Day 16 - 01 Axolotl FT ဖန်တီးရန်ကျန် (PEFT ဝင်ရန်).mp4","Day 16 - 02 Swift FT ဖန်တီးရန်ကျန် (PEFT ဝင်ရန်).mp4","Day 17 - 01 langchain InContext Learning.mp4","Day 17 - 02 langchain Prompt Template.mp4","Day 17 - 03 langchain chains.mp4","Day 17 - 04 langchain Docs Ingestion.mp4","Day 17 - 05 Introduction to RAG.mp4","Day 17 - 06 RAG in Details on Kaggle Notebook.mp4","Day 17 - 07 RAG Techanics On Kaggle Notebook.mp4","Day 17 - 08 RAG With Gradio Project.mp4","Day 17 - 09 RAG With Modular Gradio Project.mp4","Day 17 - 10 Introduction to VectorDatabase.mp4","Day 17 - 11 Chroma Database Operation.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'ai-crash-course' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":110,"declared_videos":110,"sections":[{"title":"KyawSwarHtun Videos","videos":[],"children":[{"title":"Classroom_Videos","videos":["01_Introduction_To_ReinforcementLearning.mp4","02_RLAgents_Lifecycle.mp4","03_EnvironmentModel-MDP (1).mp4","03_EnvironmentModel-MDP.mp4","04_MDP-InDetails.mp4","05_Balancing_Immediate_LongTermsGoal.mp4","06_Policy_Evaluation&Improving.mp4","07_DynamicsProgramming_PlanningAlgorithms.mp4","08_Trial_Error_Learning.mp4","09_Multi_ArmBandits_Example.mp4"],"children":[]},{"title":"RAW","videos":["Day1.mp4","Day1_ပြီးခါနီးကြားထဲထည့်ရန်.mp4","Day2_1.mp4","Day2_2.mp4","Day3.mp4"],"children":[]}]},{"title":"MinKhaungMinLwin_Videos","videos":[],"children":[{"title":"Module 1","videos":["RL 1 Agent introduction.mp4","RL 2 Key concept.mp4","RL 3 Application of RL.mp4","RL 4 Agent Environment setup.mp4","RL 5 GridWorld.mp4","RL 6 Stochastic Gridworld.mp4","RL 7 Exploration & Exploitation.mp4","RL 8 NN & RL.mp4","RL 9 OpenAI gym.mp4","RL 10 BURLAP simulations.mp4","RL 11 Summary.mp4","RL 12 MDP.mp4","RL 13 MDP (S, A, T, R).mp4","RL 14 A Policy.mp4","RL 15 MDP Policy breakdown.mp4","RL 16 MDP Rewards.mp4","RL 17 Living rewards vs Terminal rewards.mp4","RL 18 Large & Small Neg Rewards.mp4","RL 19 Opimal Policy.mp4","RL 21 Infinite vs Finite Policies.mp4","RL 22 Stationay Preferences.mp4","RL 23 Discount factor.mp4","RL 24 Discounted Rewards.mp4","RL 25 Optimal Policy vs Utility.mp4","RL 26 Bellman Optimality Equation Intro.mp4","RL 27 Bellman Recursive Defination.mp4","RL 28 MDP Terminal State.mp4","RL 29 MDP BURLAP interfaces 1.mp4","RL 30 Sample, Full model.mp4","RL 31 EnvOutcome, TransistProb, UML Diag.mp4"],"children":[]},{"title":"Module 2","videos":["RL 32 Java RL env code setup 1.mp4","RL 33 Java RL env code setup 2.mp4","RL 34 Java RL env code setup 3.mp4","RL_36_Gridworld_java_visualizer_2.mp4","RL_37_Gridworld_jav_visualizer_3.mp4","RL_38_Markov_chain.mp4","RL_39_Markov_chain_reward.mp4","RL_40_Dynamic_programming.mp4","RL_41_Planner&Learner.mp4","RL_42_Eval_policy.mp4","RL_43_Eval_policy_4_steps.mp4","RL_44_value_iteration.mp4","RL_45_Value_1st_iteration.mp4","RL_46_Value_2nd_iteration.mp4","RL_47_Policy_iteration.mp4","RL_48_Policy_eval_improve.mp4","RL_49_Bellman_equation.mp4","RL_50_Bellman_2nd_equation.mp4"],"children":[]}]},{"title":"Sir_PSA_RL_Videos","videos":["RL_chapter_01_Introduction_to_deep_reinforcement_learning.mp4","RL_chapter_02_Mathematical_foundations_of_reinforcement_learning.mp4","RL_chapter_03_Balancing_immediate_and_long-term_goals.mp4","RL_chapter_04_Balancing_the_gathering_and_use_of_information_part1_random_exploration.mp4","RL_chapter_04_Balancing_the_gathering_and_use_of_information_part2_strategic_exploration.mp4","RL_chapter_05_Evaluating_agent_s_behaviors_1_Monte-Carlo.mp4","RL_chapter_05_Evaluating_agent_s_behaviors_2_Temporal-difference.mp4","RL_chapter_05_Evaluating_agent_s_behaviors_3_MC_vs_TD.mp4","RL_chapter_05_Evaluating_agent_s_behaviors_4_N-stepTD_TDLambda.mp4","RL_chapter_05_Evaluating_agent_s_behaviors_5_MC_vs_N-stepTD_vs_TDLambda.mp4","RL_chapter_06_Improving_agent_s_behaviors_1_Monte-carlo.mp4","RL_chapter_06_Improving_agent_s_behaviors_2_SARSA.mp4","RL_chapter_06_Improving_agent_s_behaviors_3_QLearning.mp4","RL_chapter_06_Improving_agent_s_behaviors_4_GLIE.mp4","RL_chapter_06_Improving_agent_s_behaviors_5_Double_Q_Learning.mp4","RL_chapter_07_Achieving_goals_more_effectively_and_efficiently_01_introduction.mp4","RL_chapter_07_Achieving_goals_more_effectively_and_efficiently_02_SARSA_Lambda.mp4","RL_chapter_07_Achieving_goals_more_effectively_and_efficiently_03_Q_Lambda.mp4","RL_chapter_07_Achieving_goals_more_effectively_and_efficiently_04_Dyna_Q_model-based.mp4","RL_chapter_07_Achieving_goals_more_effectively_and_efficiently_05_Trajectory_Sampling_model-based.mp4","RL_chapter_08_Introduction_to_value-based_deep_rl_01_Introduction.mp4","RL_chapter_08_Introduction_to_value-based_deep_rl_02_Neural_Fitted_Q_Iteration.mp4","RL_chapter_09_More_stable_value-based_methods_01_DQN.mp4","RL_chapter_09_More_stable_value-based_methods_02_DDQN.mp4","RL_chapter_10_Sample-efficient_value-based_methods_01_Dueling_DDQN.mp4","RL_chapter_10_Sample-efficient_value-based_methods_02_PER.mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods_01_REINFORCE.mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods_02_VPG_Vanila_Policy_Gradient(Learning_a_value_function).mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods_03_A3C_Asynchronous_Advantage_Actor-Critic(Parallel_policy_updates).mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods_04_GAE_Generalized_Advantage_Estimation(robust_advantage_estimation).mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods_05_A2C_Advantage_Actor-Critic_(Synchronous_Policy_Updates).mp4","RL_chapter_12_Advanced_actor-critic_methods_01_DDPG_Deep_Deterministic_Policy_Gradient.mp4","RL_chapter_12_Advanced_actor-critic_methods_02_TD3_Twin_Delayed_DDPG.mp4","RL_chapter_12_Advanced_actor-critic_methods_03_TD3_Twin_Delayed_DDPG_Testing.mp4","RL_chapter_12_Advanced_actor-critic_methods_04_SAC_Soft_Actor-Critic.mp4","RL_chapter_12_Advanced_actor-critic_methods_05_PPO_Proximal_Policy_Optimization.mp4","RL_chapter_13_Toward_Artificial_Intelligence_01_Summarize.mp4","RL_chapter_13_Toward_Artificial_Intelligence_02_Model-based_and_Derivative-free_methods.mp4","RL_chapter_13_Toward_Artificial_Intelligence_03_AGI.mp4"],"children":[{"title":"raw_chapters","videos":["RL_chapter_05_Evaluating_agent_s_behaviors.mp4","RL_chapter_06_Improving_agent_s_behaviors.mp4","RL_chapter_07_Achieving_goals_more_effectively_and_efficiently.mp4","RL_chapter_08_Introduction_to_value-based_deep_rl.mp4","RL_chapter_09_More_stable_value-based_methods.mp4","RL_chapter_10_Sample-efficient_value-based_methods.mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods.mp4","RL_chapter_11_policy_gradient_and_actor-critic_methods_01_REINFORCE.mp4"],"children":[]}]}]}'::jsonb, true)
WHERE slug = 'reinforcement-learning-ai-agent-builder' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":3,"declared_videos":3,"sections":[{"title":"01_LLMs","videos":["LLMs_01.mp4","LLMs_02.mp4","LLMs_03.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'nlp-transformer-architectures' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":1,"declared_videos":1,"sections":[{"title":"Course videos","videos":["1 Moveit2_tutorial_package_installation.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'ros2-moveit2-robot-arm-programming' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":28,"declared_videos":28,"sections":[{"title":"zoom records","videos":["Day01_191225.mp4","Day02_201225.mp4","Day03_211225.mp4","Day04_261225_part1.mp4","Day04_261225_part2.mp4","Day04_261225_part3.mp4","Day05_271225.mp4","Day06_281225.mp4","Day07_020126.mp4","Day08_030126.mp4","Day09_040126.mp4","Day10_090126.mp4","Day11_100126.mp4","Day12_110126.mp4","Day13_160126_Exam.mp4","Day14_170126.mp4","Day15_230126.mp4","Day16_250126.mp4","Day17_300126.mp4","Day18_310126.mp4","Day19_010226.mp4","Day20_060226.mp4","Day21_070226.mp4","Day22_080226.mp4","Day23_130226.mp4","Day24_140226.mp4","Day25_150226.mp4","Day26_160226.mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'full-stack-system-architect' AND NOT (data ? 'outline');

UPDATE "02_course_table"
SET data = jsonb_set(data, '{outline}', '{"total_videos":14,"declared_videos":14,"sections":[{"title":"03 Statistic","videos":["Statistics Foundation 01 Introduction.mp4","Statistics Foundation 02 Descriptive statistics ( Central tendency, variation ).mp4","Statistics Foundation 03 Descriptive statistics ( Shape, Inferential ).mp4","Statistics Foundation 04 Inferential statistics ( Introduction to Sampling ).mp4","Statistics Foundation 05 Inferential statistics ( Introduction to T-test ).mp4","Statistics Foundation 06 Empirical Hypothesis.mp4","Statistics Foundation 07 T-test ( One sample t-test ).mp4","Statistics Foundation 08 T-test ( Paired Samples t-test ).mp4","Statistics Foundation 09 T-test ( Paired Samples t-test, Effect size, power analysis ).mp4","Statistics Foundation 10 T-test ( Two Sample Independent t-test ).mp4","Statistics Foundation 11 ANOVA.mp4","Statistics Foundation 12 Correlation.mp4","Statistics Foundation 13 Regression Analysiz ( Simple Linear Regression ).mp4","Statistics Foundation 14 How to get Sample size ( WhatSample App ).mp4"],"children":[]}]}'::jsonb, true)
WHERE slug = 'mathematics-for-robotics-and-ai' AND NOT (data ? 'outline');
