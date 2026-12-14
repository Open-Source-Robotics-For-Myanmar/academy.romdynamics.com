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
    ADD COLUMN IF NOT EXISTS education_or_career text;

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
