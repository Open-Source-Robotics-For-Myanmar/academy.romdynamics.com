"""Only runs inside tests/phase6.py with disposable MongoDB and mock Telegram."""
import base64
import io
import os
import time
import ssl
from datetime import datetime, timedelta, timezone
from urllib.parse import urlparse

import httpx
from bson import json_util
from pymongo import MongoClient
from PIL import Image

client = httpx.Client(base_url="http://00_nginx_proxy/api/", timeout=20,
                      headers={"Host":"studentportal.romdynamics.com"})
# The admin console is not routable through the public gateway. Inside the
# Compose network it is reached directly (in production via Tailscale only).
admin_client = httpx.Client(base_url="http://02_admin_landing_webapp:8080/api/",
                            timeout=20)


def api(method, url, token="", status=200, **values):
    headers = {"Authorization":"Bearer "+token} if token else {}
    transport = admin_client if url.startswith("admin/") else client
    response = transport.request(method,url,headers=headers,json=values or None)
    assert response.status_code == status, (url,response.status_code,response.text[:160])
    return response.json() if "json" in response.headers.get("content-type","") else response.content


def push(i, action, payment, actor=77):
    httpx.post("http://botmock:8000/push",json={"update_id":i,"callback_query":{
        "from":{"id":actor},"message":{"chat":{"id":77},"message_id":17},
        "id":str(i),"data":action+":"+payment}}).raise_for_status()
    for _ in range(50):
        events = httpx.post("http://botmock:8000/events").json()["result"]
        if events.count("answerCallbackQuery") >= i:
            return
        time.sleep(.2)
    raise AssertionError("Callback timeout")


def portal_db():
    """Connect to the student database named in DATABASE_URL (MongoDB URI)."""
    uri = os.environ["DATABASE_URL"]
    name = (urlparse(uri).path.lstrip("/").split("?", 1)[0]
            or os.environ.get("MONGO_DB", "romdynamics"))
    return MongoClient(uri, serverSelectionTimeoutMS=5000, tz_aware=True)[name]


db = portal_db()


tls = ssl.create_default_context(cafile="/test-ca.pem")
assert httpx.get("https://learn.romdynamics.com/api/pcd/rate",verify=tls).status_code == 200
redirect = httpx.get("http://learn.romdynamics.com/api/courses/")
assert redirect.status_code == 308 and redirect.headers["location"] == "https://learn.romdynamics.com/api/courses/"
assert len(api("GET","courses/")["items"]) == 27  # 21 course-list + 6 diploma entries
assert api("GET","telegram-bot/health")["reviews"]
api("GET","wallet/",status=401)
profile = dict(phone_number="+95900000123",country="Myanmar",education_or_career="Engineering")
details = dict(email="learner@example.test",password="Example-pass-1")
token = api("POST","auth/signup",status=201,full_name="Learner",**profile,**details)["access_token"]
api("POST","auth/signup",status=409,full_name="Learner",**profile,**details)
api("POST","auth/password-help",status=202,email=details["email"],contact_via="phone")
api("POST","auth/logout",token)
api("GET","auth/me",token,status=401)
token = api("POST","auth/signin",**details)["access_token"]
api("POST","auth/reset-password",**details,new_password="Changed-Example")
api("GET","auth/me",token,status=401)
api("POST","auth/signin",status=401,**details)
details["password"]="Changed-Example"
token = api("POST","auth/signin",**details)["access_token"]
other = api("POST","auth/signin",email="romdynamics@gmail.com",password="Example-test-1234")["access_token"]
assert api("GET","auth/me",other)["role"] == "ADMIN"
assert db["password_help_requests"].count_documents({}) == 1
assert db["users"].find_one({"email": details["email"]})["country"] == "Myanmar"
events = {doc["event"] for doc in db["login_history"].find({}, {"event": 1})}
assert {"SIGNUP","SIGNIN","SIGNIN_FAILED","LOGOUT","PASSWORD_RESET"}.issubset(events)
assert api("GET","wallet/",token)["balance"] == 0
api("PUT","pcd/rate",token,status=403,mmk_per_pcd=10)
selection = {"course_slug":"ai-crash-course","fee_index":0}
api("POST","payments/checkout",status=401,**selection)
api("POST","payments/checkout",token,status=422,amount_mmk=1,**selection)
api("POST","payments/checkout",token,status=409,course_slug="ai-engineering",fee_index=0)
quote = api("POST","payments/checkout",token,status=201,**selection)
assert quote["amount_mmk"] == 500000 and float(quote["pcd"]) == 100
pid = quote["id"]
other_draft = api("POST","payments/checkout",token,status=201,**selection)["id"]
for i in [0,1]:
    assert api("GET",f"payments/{pid}/info/{i}",token).startswith(b"\xff\xd8")
api("GET",f"payments/{pid}/info/0",other,status=404)
b = io.BytesIO()
Image.new("RGB",(128,128)).save(b,"PNG")
receipt = dict(transaction_id="TX-0001",screenshot=base64.b64encode(b.getvalue()).decode())
api("POST",f"payments/{pid}/submit",token,status=422,transaction_id="ABC",screenshot="AAAA")
api("POST",f"payments/{pid}/submit",other,status=404,**receipt)
assert api("POST",f"payments/{pid}/submit",token,**receipt)["notified"]
api("POST","payments/checkout",token,status=409,**selection)
api("GET",f"payments/{other_draft}/info/0",token,status=409)
api("POST",f"payments/{other_draft}/submit",token,status=409,
    **dict(receipt, transaction_id="TX-DUPLICATE"))
assert "ai-crash-course" in api("GET","wallet/learning",token)["owned_slugs"]
assert "sendPhoto" in httpx.post("http://botmock:8000/events").json()["result"]
api("GET",f"payments/{pid}/receipt",token,status=403)
assert api("GET",f"payments/{pid}/receipt",other).startswith(b"\xff\xd8")
api("POST",f"wallet/reviews/{pid}",token,status=403,decision="APPROVED")
api("POST",f"wallet/internal/telegram/{pid}",token,status=404,decision="APPROVED")
adm = api("POST","admin/auth/signin",
          username="admin@example.com",password="Admin-test-1234")["access_token"]
assert api("GET","admin/auth/me",adm)["role"] == "ADMIN"
for _ in range(2):
    api("POST","admin/auth/signin",status=401,
        username="admin@example.com",password="test-invalid")
blocked = admin_client.post("admin/auth/signin",json={
    "username":"admin@example.com","password":"test-invalid",
})
assert blocked.status_code == 429 and int(blocked.headers["Retry-After"]) > 0
api("PUT","pcd/rate",adm,mmk_per_pcd=10000)
push(1,"APPROVED",pid,actor=99)
assert api("GET","wallet/",token)["balance"] == 0
push(2,"APPROVED",pid)
push(3,"APPROVED",pid)
api("POST",f"wallet/reviews/{pid}",other,decision="APPROVED")
assert float(api("GET","wallet/",token)["balance"]) == 100
learning = api("GET","wallet/learning",token)["items"]
assert any(item["slug"] == "ai-crash-course" for item in learning)
notice = api("GET","wallet/notifications",token)
assert notice["unread"] >= 1
assert any(item["type"] == "PAYMENT_APPROVED" for item in notice["items"])
api("POST","payments/checkout",token,status=409,**selection)
api("POST",f"payments/{other_draft}/submit",token,status=409,
    **dict(receipt, transaction_id="TX-DUPLICATE"))
second_course = {"course_slug":"embedded-linux","fee_index":0}
q = api("POST","payments/checkout",token,status=201,**second_course)
assert float(q["pcd"]) == 50
api("POST",f"payments/{q['id']}/submit",token,status=409,**receipt)
receipt["transaction_id"]="TX-0002"
api("POST",f"payments/{q['id']}/submit",token,**receipt)
push(4,"REJECTED",q["id"])
assert float(api("GET","wallet/",token)["balance"]) == 100
assert not api("GET","payments/pending",other)["items"]
assert api("GET","wallet/",other)["balance"] == 0

# The admin console review path creates the same student credit and notice.
admin_purchase = api("POST","payments/checkout",token,status=201,**second_course)
admin_receipt = dict(receipt, transaction_id="TX-ADMIN-1")
api("POST",f"payments/{admin_purchase['id']}/submit",token,**admin_receipt)
admin_review = api(
    "POST",f"admin/payments/{admin_purchase['id']}/review",adm,
    decision="APPROVED",
)
assert admin_review["decision"] == "APPROVED"
assert float(api("GET","wallet/",token)["balance"]) == 150
assert any(item["slug"] == "ai-crash-course"
           for item in api("GET","wallet/learning",token)["items"])
api("POST","wallet/notifications/read-all",token)
assert api("GET","wallet/notifications",token)["unread"] == 0

for i in range(2):
    api("POST","auth/signin",status=401,email=details["email"],password="test-invalid")
blocked = client.post("auth/signin",json={
    "email": details["email"], "password": "test-invalid",
})
assert blocked.status_code == 429 and int(blocked.headers["Retry-After"]) > 0
lockout = db["login_lockouts"].find_one({"_id": "signin:" + details["email"]})
assert lockout["failed_attempts"] == 3
db["login_lockouts"].update_one(
    {"_id": lockout["_id"]},
    {"$set": {"locked_until": datetime.now(timezone.utc) - timedelta(seconds=1)}},
)
blocked = client.post("auth/signin",json={
    "email": details["email"], "password": "test-invalid",
})
assert blocked.status_code == 429
assert 90 < int(blocked.headers["Retry-After"]) <= 120

# The public gateway must not expose the admin console or admin APIs.
assert client.get("admin/summary").status_code == 404
assert client.get("admin/auth/me").status_code == 404

# Phase 7: both databases can be backed up and restored from the admin console API.
assert isinstance(api("GET","admin/backups",adm)["items"], list)
for database in ("student", "admin"):
    made = api("POST","admin/backups",adm,database=database)
    assert made["database"] == database and made["name"].startswith(database + "-")
    names = [item["name"] for item in api("GET","admin/backups",adm)["items"]]
    assert made["name"] in names
    restored = api("POST",f"admin/backups/{made['name']}/restore",adm,
                   database=database,confirm=True)
    assert restored["ok"] is True
# Every collection survives the backup/restore round-trip and stays queryable.
assert db["users"].find_one({"email": details["email"]}) is not None
assert db["password_help_requests"].count_documents({}) == 1
assert db["login_history"].count_documents({}) >= 5

# Phase 9: plain JSON downloads, including a single combined 'all' export.
everything = api("POST","admin/backups",adm,database="all")
assert everything["database"] == "all" and len(everything["items"]) == 2
assert {item["database"] for item in everything["items"]} == {"student","admin"}
combined = admin_client.get("admin/backups/export",params={"database":"all"},
                      headers={"Authorization":"Bearer "+adm})
assert combined.status_code == 200
all_export = json_util.loads(combined.content)
assert all_export and b'"student"' in combined.content and b'"admin"' in combined.content
single = admin_client.get(f"admin/backups/{made['name']}/json",
                    headers={"Authorization":"Bearer "+adm})
assert single.status_code == 200
assert json_util.loads(single.content)
assert ".json" in single.headers.get("content-disposition","")
response = admin_client.get("admin/backups/export",params={"database":"student"},
                      headers={"Authorization":"Bearer "+adm})
assert response.status_code == 200 and ".json" in response.headers.get(
    "content-disposition","")

# Course Markdown files seed the catalogue and are editable by admins only.
courses = api("GET","admin/courses",adm)["items"]
assert any(c["slug"] == "robotics-developer" and c["total_videos"] == 305
           for c in courses)
markdown_file = api("GET","admin/courses/robotics-developer/markdown",adm)
assert markdown_file["source_file"].startswith("01_courses/")
assert markdown_file["markdown"].startswith("---\n")
outline = api("GET","admin/courses/robotics-developer/outline",adm)["outline"]
assert outline["total_videos"] == 305 and outline["sections"]
api("GET","admin/courses/robotics-developer/outline",token,status=401)
saved = api("PUT","admin/courses/robotics-developer/outline",adm,outline=outline)
assert saved["ok"] is True and saved["total_videos"] == 305
assert api("GET","admin/courses/robotics-developer/outline",adm)[
    "outline"]["total_videos"] == 305

# New courses are created from the notepad-style Markdown template and saved
# in the temporary course-source folder before they are synced into MongoDB.
template_response = admin_client.get(
    "admin/courses/template",
    params={"course_type": "course"},
    headers={"Authorization": "Bearer " + adm},
)
assert template_response.status_code == 200
template = template_response.json()["markdown"]
assert 'course_id: "028"' in template
created_course = api(
    "POST", "admin/courses", adm, status=201,
    course_type="course", markdown=template,
)
assert created_course["ok"] and created_course["source_file"].startswith("01_courses/")
created_markdown = api(
    "GET", f"admin/courses/{created_course['slug']}/markdown", adm,
)
edited_markdown = created_markdown["markdown"].replace(
    "title: New course title", "title: Integration Test Course"
).replace("1. `Lesson name`", "1. `First lesson`\n2. `Second lesson`")
updated_course = api(
    "PUT", f"admin/courses/{created_course['slug']}/markdown", adm,
    markdown=edited_markdown,
)
assert updated_course["total_videos"] == 2
assert any(c["slug"] == created_course["slug"] and c["total_videos"] == 2
           for c in api("GET", "admin/courses", adm)["items"])

# Phase 10 — profile edits require the current password and are audited.
profile_before = api("GET","auth/profile",token)
assert profile_before["email"] == details["email"]
assert profile_before["visibility"] == "PRIVATE"
api("PUT","auth/profile",token,status=401,
    full_name="Intruder",password="definitely-wrong")
renamed = api("PUT","auth/profile",token,full_name="Renamed Learner",
              icon="rocket",country="Myanmar",visibility="PUBLIC",
              password=details["password"])
assert renamed["fullName"] == "Renamed Learner" and renamed["icon"] == "rocket"
assert renamed["visibility"] == "PUBLIC"
assert any(item["fullName"] == "Renamed Learner"
           for item in api("GET","auth/directory",other)["items"])
changes = api("GET","auth/profile/changes",token)["items"]
assert any(c["field"] == "full_name" and c["newValue"] == "Renamed Learner"
           for c in changes)
assert any(c["field"] == "icon" and c["newValue"] == "rocket" for c in changes)

# Admin console sees and manages the same users/payments from the student database.
summary = api("GET","admin/summary",adm)
assert summary["users"] >= 1 and "activeSessions" in summary
users = api("GET","admin/users",adm,q="learner")["items"]
assert any(u["email"] == details["email"] for u in users)
assert isinstance(api("GET","admin/payments",adm)["items"], list)
student_id = next(u["id"] for u in users if u["email"] == details["email"])
api("POST","admin/users/%s/approve" % student_id,adm,approved=True)
detail = api("GET","admin/users/%s" % student_id,adm)
assert detail["email"] == details["email"] and detail["fullName"] == "Renamed Learner"
assert isinstance(detail["courses"], list) and detail["courses"]
assert "wallet" in detail and isinstance(detail["logins"], list)
assert any(c["field"] == "icon" for c in detail["changes"])


# Admin console reviews a payment directly (no student-id collision).
admin_checkout = api("POST","payments/checkout",token,status=201,
                     course_slug="embedded-controller-stm32",fee_index=0)
receipt["transaction_id"]="TX-ADMIN-CONSOLE"
api("POST","payments/%s/submit" % admin_checkout["id"],token,**receipt)
api("POST","admin/payments/%s/review" % admin_checkout["id"],adm,decision="APPROVED")
assert float(api("GET","wallet/",token)["balance"]) > 100
assert any(item["slug"] == "ai-crash-course"
           for item in api("GET","wallet/learning",token)["items"])
notifications = api("GET","wallet/notifications",token)
assert any(item["type"] == "PAYMENT_APPROVED" for item in notifications["items"])

# User-initiated account close locks sign-in but preserves historical records.
closed_details = {"email": "closed@example.test", "password": "Close-pass-1"}
closed = api("POST","auth/signup",status=201,full_name="Closing Learner",
             **profile,**closed_details)
closed_token = closed["access_token"]
assert api("DELETE","auth/account",closed_token,password=closed_details["password"])[
    "account_status"] == "LOCKED"
api("GET","auth/me",closed_token,status=401)
api("POST","auth/signin",status=403,**closed_details)
closed_row = db["users"].find_one({"email": closed_details["email"]})
assert closed_row and closed_row["is_active"] is False
assert db["profile_changes"].find_one({
    "user_id": closed_row["id"], "field": "account_status",
}) is not None
print("PASS: UTC API data, escalating student/admin lockouts, profile privacy/close, My Learning, payment approval/credit/notifications, and core integration flows")


# Email settings live in the private admin database and are password write-only.
assert admin_client.get("admin/email/settings").status_code == 401
settings = api("GET","admin/email/settings",adm)
assert settings["configured"] is False and settings["password_set"] is False
saved = api("PUT","admin/email/settings",adm,host="127.0.0.1",port=1,
            security="none",username="academy@romdynamics.com",
            password="test-smtp-secret",from_email="academy@romdynamics.com",
            from_name="ROM Dynamics Academy",reply_to="",
            timeout_seconds=3)
assert saved["configured"] is True and saved["password_set"] is True
assert "password" not in saved and "test-smtp-secret" not in str(saved)
saved_again = api("PUT","admin/email/settings",adm,host="127.0.0.1",port=1,
                  security="none",username="academy@romdynamics.com",
                  from_email="academy@romdynamics.com",
                  from_name="ROM Dynamics Academy",reply_to="",
                  timeout_seconds=3)
assert saved_again["password_set"] is True
assert "test-smtp-secret" not in str(api("GET","admin/email/settings",adm))
api("POST","admin/email/test",adm,status=502,to="admin@example.com")
