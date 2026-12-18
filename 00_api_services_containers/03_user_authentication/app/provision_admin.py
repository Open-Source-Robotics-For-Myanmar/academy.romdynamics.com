"""Create the reserved administrator locally. Never promote a self-signup."""
import getpass
import sys

from app.main import ADMIN_EMAIL, provision_admin as create_administrator


def provision():
    if not ADMIN_EMAIL:
        sys.exit("Configure ADMIN_EMAIL first.")
    password = getpass.getpass("New administrator password: ") if sys.stdin.isatty() else sys.stdin.readline().rstrip("\n")
    if not 12 <= len(password.encode()) <= 72:
        sys.exit("Use 12 to 72 bytes for the administrator password.")
    try:
        create_administrator(ADMIN_EMAIL, password)
    except ValueError as exc:
        sys.exit(str(exc))
    print("Administrator created.")


if __name__ == "__main__":
    provision()
