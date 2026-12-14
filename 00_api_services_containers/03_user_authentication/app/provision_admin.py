"""Create the reserved administrator locally. Never promote a self-signup."""
import getpass
import sys

import bcrypt
from app.main import ADMIN_EMAIL, USERS, db_connect


def provision():
    if not ADMIN_EMAIL:
        sys.exit("Configure ADMIN_EMAIL first.")
    password = getpass.getpass("New administrator password: ") if sys.stdin.isatty() else sys.stdin.readline().rstrip("\n")
    if not 12 <= len(password.encode()) <= 72:
        sys.exit("Use 12 to 72 bytes for the administrator password.")
    with db_connect() as conn:
        row = conn.execute(
            f"""INSERT INTO {USERS}(full_name,email,role,password_hash)
                VALUES ('Academy administrator',%s,'ADMIN',%s)
                ON CONFLICT DO NOTHING RETURNING id""",
            (ADMIN_EMAIL, bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()),
        ).fetchone()
        if not row:
            sys.exit("This email is already registered. No account was changed.")
    print("Administrator created.")


if __name__ == "__main__":
    provision()
