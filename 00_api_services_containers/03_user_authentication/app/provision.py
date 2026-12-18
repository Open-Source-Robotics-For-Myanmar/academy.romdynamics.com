"""Alias so ``python -m app.provision`` works alongside ``app.provision_admin``."""
from app.provision_admin import provision


if __name__ == "__main__":
    provision()
