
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
