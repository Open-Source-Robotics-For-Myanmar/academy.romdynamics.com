"""Create or reset the single administrator account from the environment.

Run with: docker compose exec 11_admin_authentication python -m app.provision
"""
import getpass
import sys

import bcrypt

from app.main import ADMIN_EMAIL, ADMINS, db_connect


def provision() -> None:
    if not ADMIN_EMAIL:
        sys.exit("Configure ADMIN_EMAIL first.")
    password = (
        getpass.getpass("New administrator password: ")
        if sys.stdin.isatty()
        else sys.stdin.readline().rstrip("\n")
    )
    if not 12 <= len(password.encode()) <= 72:
        sys.exit("Use 12 to 72 bytes for the administrator password.")
    hashed = bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()
    with db_connect() as conn:
        conn.execute(
            f"""INSERT INTO {ADMINS}(email,full_name,password_hash)
                VALUES (%s,'Administrator',%s)
                ON CONFLICT (email) DO UPDATE
                SET password_hash=EXCLUDED.password_hash,updated_at=now()""",
            (ADMIN_EMAIL, hashed),
        )
        conn.execute(
            'UPDATE "11_admin_sessions" SET revoked_at=now() WHERE revoked_at IS NULL'
        )
        conn.commit()
    print("Administrator account ready; all sessions were revoked.")


if __name__ == "__main__":
    provision()
