-- Phase 3 course catalogue: the single source of truth for the landing app.
-- 02_courses executes this file on startup, so the JSON catalogue is no longer
-- the source of course data. The table stores the API document per course slug.

CREATE TABLE IF NOT EXISTS "02_course_table" (
    slug text PRIMARY KEY,
    data jsonb NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO "02_course_table" (slug, data) VALUES
('robotics-engineering', '{"slug":"robotics-engineering","title":"Professional Robotic Engineering Diploma","category":"Robotics","duration":"1 year","summary":"Build a foundation in robot software, embedded systems and autonomous navigation.","fees":[{"mode":"In campus","amount":800000,"basis":"month"},{"mode":"Online live","amount":500000,"basis":"month"},{"mode":"Online recording","amount":350000,"basis":"month"}],"modules":["Linux","Advanced C++","ROS 2 Basic & Intermediate","Build Autonomous Mobile Robot","Embedded Programming","ROS 2 SLAM","SLAM Tuning and Cartographer","Navigation 2","Industrial Mobile Robot","micro ROS"],"availability":"contact_to_confirm","source_checked":"2026-12-13","premium_credit":null}'::jsonb),
('robotics-developer', '{"slug":"robotics-developer","title":"Robotics Developer Class","category":"Robotics","duration":"4 months","summary":"Learn the Linux, C++ and ROS 2 skills used to develop and simulate robots.","fees":[{"mode":"Online recording","amount":350000,"basis":"module"}],"modules":["Linux Foundation","C++ Programming","Introduction to ROS2","ROS2 Intermediate — Simulation"],"availability":"contact_to_confirm","source_checked":"2026-12-13","premium_credit":null}'::jsonb),
('ai-crash-course', '{"slug":"ai-crash-course","title":"AI Crash Course","category":"Artificial Intelligence","duration":"3 months","summary":"Explore mathematical foundations, machine learning, neural networks and intelligent agents.","fees":[{"mode":"Online recording · advertised offer","amount":500000,"basis":"course"}],"modules":["Machine Learning & Mathematics","Deep Learning","Large Language Models & AI Agents","Reinforcement Learning"],"availability":"contact_to_confirm","source_checked":"2026-12-13","premium_credit":null}'::jsonb),
('ai-engineering', '{"slug":"ai-engineering","title":"Professional AI Engineering Diploma","category":"Artificial Intelligence","duration":"6 months","summary":"A structured pathway into mathematical foundations and applied AI systems.","fees":[],"modules":[],"availability":"temporarily_closed","source_checked":"2026-12-13","premium_credit":null}'::jsonb)
ON CONFLICT (slug) DO UPDATE SET data = EXCLUDED.data;
