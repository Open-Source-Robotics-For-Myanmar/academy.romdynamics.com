"""Run from the repository root with python3 tests/phase6.py."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import uuid


def run(certs):
    project = "phase6-" + uuid.uuid4().hex[:10]
    config = json.loads(subprocess.check_output(
        ["docker","compose","--env-file",".env.example","config","--format","json"],
        env={"PATH": os.environ["PATH"]}))
    services = config["services"]
    volumes = config["volumes"]
    # Compose's main file assigns stable volume names. Isolate these test
    # volumes from the running development/staging MongoDB data.
    volumes["phase1_admin_mongo_data"]["name"] = f"{project}-admin-mongo"
    volumes["phase1_admin_backups"]["name"] = f"{project}-admin-backups"
    volumes["phase1_tailscale_state"]["name"] = f"{project}-tailscale"
    config = {"services": services, "volumes": volumes,
              "networks":{"default":{"internal":True}}}
    assert [p["published"] for p in services["00_nginx_proxy"]["ports"]] == ["80"]
    cert = certs / "certificate.pem"
    key = certs / "private.pem"
    subprocess.run(["openssl","req","-x509","-nodes","-newkey","rsa:2048","-days","1",
                    "-subj","/CN=learn.romdynamics.com","-addext","subjectAltName=DNS:learn.romdynamics.com",
                    "-keyout",str(key),"-out",str(cert)],check=True,stderr=subprocess.DEVNULL)
    production = json.loads(subprocess.check_output(
        ["docker","compose","--env-file",".env.example","config","--format","json"],
        env={"PATH":os.environ["PATH"],"APP_ENV":"production","SSL_CERT_HOST":str(cert),
             "SSL_KEY_HOST":str(key)}))["services"]["00_nginx_proxy"]
    assert {p["published"] for p in production["ports"]} == {"80","443"}
    services["tls"] = production
    course_data = certs / "course_data"
    shutil.copytree(
        Path("00_api_services_containers/01_mongo_database/database_design/"
             "mongodb_database_design_v1").resolve(),
        course_data,
    )
    for service_name in ("02_courses", "12_admin_managements_api"):
        service = services[service_name]
        for mount in service.get("volumes", []):
            if mount.get("target") in ("/app/course_data", "/course_data"):
                mount["source"] = str(course_data)
    for service in services.values():
        service.pop("container_name")
        service.pop("networks")
        service.pop("ports", None)
        service.pop("restart", None)
    production["networks"]={"default":{"aliases":["learn.romdynamics.com"]}}
    db = services["01_mongo_database"]
    # Drop only the data volume so tmpfs is used, keeping the read-only course
    # seeder mounts intact for startup seeding.
    db["volumes"] = [v for v in db.get("volumes", [])
                     if v.get("source") != "phase1_mongo_data"]
    db["tmpfs"] = ["/data/db"]
    payments = services["04_courses_payments"]
    payments["volumes"] = [v for v in payments["volumes"] if v["target"] != "/app/assets_storage"]
    payments["tmpfs"] = ["/app/assets_storage:uid=1000,gid=1000,mode=0700"]
    tests = str(Path("tests").resolve()) + ":/tests:ro"
    payments["volumes"].extend([tests,str(cert)+":/test-ca.pem:ro"])
    services["botmock"] = {"image":"python:3.12-slim",
                           "environment":{"TZ":"UTC"}, "volumes":[tests],
                           "command":["python","/tests/mock_telegram.py"]}
    telegram = services["08_telegram_bot_monitoring_api_logs"]
    telegram["environment"].update(TELEGRAM_API_BASE="http://botmock:8000",
        TELEGRAM_GROUP_CHAT_ID="77",TELEGRAM_BOT_TOKEN="test")
    for svc in [telegram,services["05_students_wallet"]]:
        svc["environment"].update(TELEGRAM_ADMIN_USER_CHAT_ID="77,88")
    services["11_admin_authentication"]["environment"].update(
        ADMIN_EMAIL="admin@example.com", ADMIN_PASSWORD="Admin-test-1234",
        ADMIN_AUTH_SECRET="admin-test-secret")
    with tempfile.NamedTemporaryFile(mode="w", suffix=".json") as f:
        json.dump(config, f)
        f.flush()
        dc = ["docker","compose","-p",project,"-f",f.name]
        try:
            subprocess.run(dc+["up","-d","--build","--wait","--wait-timeout","140"],check=True)
            subprocess.run(dc+["exec","-T","03_user_authentication","python","-m","app.provision_admin"],
                           input=b"Example-test-1234\n",check=True)
            subprocess.run(dc+["exec","-T","04_courses_payments","python","/tests/check_portal.py"],check=True)
        except subprocess.CalledProcessError:
            subprocess.run(dc+["logs","--tail=8"])
            raise
        finally:
            subprocess.run(dc+["down","--volumes","--timeout","2"],check=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        run(Path(directory))
