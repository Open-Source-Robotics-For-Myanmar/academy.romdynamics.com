

- ဒီ 02_admin_landing_webapp သည်၊ container တစ်လုံးနှင့် run မည်ဖြစ်ပြီး၊ 00_api_services_containers/00_nginx_proxy မှဖြတ်ကျော်ကာ 00_api_services_containers/07_premium_credit_dingar ကိုခေါ်ယူပြီး dignar ပေါက်စျေးကို သတ်မှတ်ပေးမည်ဖြစ်သည်။ 


- sign, signup လုပ်ထားသော user accounts အားလုံးကို manage, log, locked, unlocked, approve, payment စတာအားလုံးကို manage  လုပ်နိုင်ရမည်။ 

- telegram bot management လည်းလုပ်နိုင်ရမှာဖြစ်ပါတယ်။ 

- 02_admin_landing_webapp ထဲတွင် database နှစ်ခုလုံးကိုလည်း backup, restore  လုပ်နိုင်ရမှာဖြစ်ပါတယ်။ 

- flutter နဲ့ရေးပါမယ်။ 
Google GCP UI တွေမှာအသုံးပြုတဲ့ material UI. လိုမျိုး တွေက ကျစ်လစ်ပြီး ဘယ် device မဆို resolution, aspects ratio ကောင်းကာင်းးနဲ့ responsive ဖြစ်တယ်။ အာ့လို UI components တွေက ဘယ်လိုရေးထားလဲ ငါ့အခု webapp ကို flutter နဲ့ရေးနေပါတယ်၊ ဒါပေမယ့ UI က size fix ဖြစ်နေပါတယ်။

အဲဒီလို UI တွေမှာ အဓိက နည်းပညာ ၄ ခု ပါဝင်ပါတယ်။

မင်း Flutter နဲ့ရေးနေတဲ့ Web App မှာ UI size တွေ Fixed ဖြစ်နေတယ်ဆိုရင် ပြဿနာက Flutter မဟုတ်ပါဘူး။ UI တည်ဆောက်တဲ့ Architecture နဲ့ Layout Strategy မှာ ပြဿနာရှိနေတာ ဖြစ်နိုင်ပါတယ်။
Design System    Color, Typography, Spacing, Radius စံသတ်မှတ်ချက်
Responsive Layout     Screen Width အလိုက် Layout ပြောင်းခြင်း
Adaptive Components     Device အလိုက် Component ပြောင်းခြင်း
Constraint-based Layout     Component ရဲ့ အရွယ်အစားကို Parent Space အပေါ် မူတည်စေခြင်း

Flutter ရဲ့ Official Documentation မှာလည်း Responsive နဲ့ Adaptive Design အတွက် ဒီနည်းလမ်းတွေကို အဓိကအကြံပြုထားပါတယ်

LayoutBuilder               Parent ရဲ့ available width / height ကိုတိုင်းတာပြီး Layout ပြောင်းပေးတယ်။
MediaQuery                   App window ရဲ့ လက်ရှိ dimensions ကို သိနိုင်တယ်။
Expanded / Flexible          ကျန်ရှိနေတဲ့ space ကို အချိုးကျ ခွဲဝေပေးတယ်။
GridView / Wrap             Screen အကျယ်အလိုက် Column အရေအတွက်နဲ့ Component နေရာချထားမှု ပြောင်းပေးတယ်။

- Testing အတွက် studentportal.bynrobotics.com နဲ့ run မှာဖြစ်ပါတယ်။ Testing ဖြစ်တဲ့အတွက် ssl certificate မသုံးပဲ port 8080 နဲ့ run မှာဖြစ်ပါတယ်။ 01_student_landing_webapp ကတော့ port 80 နဲ့ run နေပါတယ်။ 

- 00_api_services_containers/08_telegram_bot_monitoring_api_logs သည်၊ လောလောဆယ်မှာ telegram bot က admin ရဲ့ chat, group chat တွေကိုပဲ audit logs တွေကို ပို့နေမှာဖြစ်ပါတယ်။ 00_api_services_containers/08_telegram_bot_monitoring_api_logs/README.md ထဲမှာကြည့်ပါ။ 

02_admin_landing_webapp အတွက် api call တွေသည် တခြား student_landing_webapp အသုံးပြုသော api နှင့် authentication များ မရှုပ်ထွေးစေရန်အတွက်၊ 

00_api_services_containers/11_admin_authentication
00_api_services_containers/12_admin_managements_api
00_api_services_containers/13_admin_mongo_database admin အတွက် သီးသန့် database တစ်လုံးနဲ့အလုပ်လုပ်ကြမည်ဖြစ်သည်၊ သို့သော ထုံးစံအတိုင်းပဲ adminportal သည် 
00_api_services_containers/01_mongo_database ရှိ student portal အတွက် data တွေကို handle လုပ်နိုင်ပြီး manage လုပ်နိုင်ရမည်ဖြစ်သည်။ ထို database အတွက် လိုအပ်တဲ့ api function တွေကိုတော့ 00_api_services_containers/12_admin_managements_api ထဲမှာ စုပေါင်းရေးသားမည်ဖြစ်သည်။ 




- TODO,

နောက်ပိုင်းကျရင် ဒီ subdomain , port ကိုခွဲထားတာကို မသုံးပဲနဲ့ admin portal အတွက် သီးသန့် tailscale vpn tunnel ကို container တစ်လုံးနဲ့ဖန်တီးပြီး ပေါ်ကနေပဲ သွားနိုင်အောင်လုပ်ပါမယ်။ အခုမလုပ်သေးပါ။

## Phase 7 — container implementation (in progress)

The webapp now runs as its own container, mirroring `01_student_landing_webapp`:

| File | Responsibility |
| --- | --- |
| `Dockerfile`, `nginx.conf` | `nginx:1.28-alpine`, static SPA on 8080, `/health`, admin `/api/` forwarded directly to the internal admin services |
| `build.sh` | `flutter build web --release --no-web-resources-cdn` → `public/` (the image copies `public/`) |
| `flutter_app/lib/` | Material 3 admin console: responsive drawer/rail shell, overview, users, payments, PCD rate, Telegram, Email, backups and courses pages |
| `compose.yaml` | `02_admin_landing_webapp` service, container name `02_admin_landing_webapp` |

Build and run:

```bash
./build.sh                                   # Flutter build inside android-app-toolbox:22.04
APP_ENV=staging docker compose up -d --build 02_admin_landing_webapp
```

`build.sh` mounts `flutter_app/` at `/workspace` in the toolbox image, reuses the
`toolbox-pub` volume for the pub cache, and copies the resulting `build/web/`
into `public/` so the container only needs static files.

No environment publishes the admin console on a host port. It is reachable only
through the tailnet served by `00_api_services_containers/09_tailscale_vpn_tunnel`
(`tailscale serve`, no Funnel). The public `00_nginx_proxy` gateway also returns
404 for `/api/admin/`; the admin nginx proxies `/api/admin/auth/` to
`11_admin_authentication`, `/api/admin/` to `12_admin_managements_api` and
`/api/pcd/` to `07_premium_credit_dingar` directly inside the Compose network.
See `00_api_services_containers/09_tailscale_vpn_tunnel/README.md` for setup.

Responsive architecture follows the student app: `LayoutBuilder` measures the
available space, `MediaQuery.textScalerOf` raises the rail threshold when text
is enlarged, and `Wrap`/`ConstrainedBox`/`Expanded` size cards from the parent
instead of fixed pixels.

### Email client

The **Email** page configures the MXroute SMTP account for
`academy@romdynamics.com` and sends email from the admin console. Settings are
stored in `13_admin_mongo_database.email_settings` (`_id: "smtp"`) through
`12_admin_managements_api`; the password is write-only in the API. The actual
SMTP delivery is performed by `00_api_services_containers/10_email_sender`.
Enter the MXroute control panel's SMTP host, port (587 STARTTLS or 465 SSL/TLS),
mailbox password and sender details, then save. See
`00_api_services_containers/10_email_sender/README.md`.

### Database backup and restore

Both databases can be backed up and restored from the **Backups** page:

- `01_mongo_database` (student portal data), and
- `13_admin_mongo_database` (private admin data).

The API lives in `00_api_services_containers/12_admin_managements_api` and is
reached through `/api/admin/backups`. It dumps every collection of the selected
database to Extended JSON (`bson.json_util`) in the shared
`phase1_admin_backups` volume; a restore loads that JSON back with
`json_util.loads` and is only executed when the caller sends `confirm: true`.
Restore is destructive and the UI asks for confirmation first. Both endpoints
require an administrator token.

Backups can also be downloaded as plain `.json` files:
`GET /api/admin/backups/{name}/json` serves a stored backup as JSON, and
`GET /api/admin/backups/export?database=student|admin|all` generates a fresh
export. Selecting `all` returns **one** `.json` containing both databases. The
console starts that download immediately after a backup (no second click) and
also shows a **Download .json** button on every backup row. Both nginx proxy
layers allow 180 seconds for these responses.

### Course Markdown

The **Courses** page provides a Notepad-style editor for each course's Markdown
file. **New course** and **New diploma** open a template; saving writes the file
to `01_courses/` or `02_diploma_courses/` on the server and immediately syncs
its YAML metadata and video outline into MongoDB. Existing course files can be
opened and edited from the same page. See
`00_api_services_containers/01_mongo_database/database_design/mongodb_database_design_v1/COURSE_EDITING.md`
for the format. Markdown files are the course source of truth.

Container/image naming follows the repository rules: staging containers use
`staging_<folder>`, development uses `development_<folder>`, and images are
`romrobotics/academy:<folder>`.

### Backend status

`11_admin_authentication`, `12_admin_managements_api` and
`13_admin_mongo_database` are all implemented and wired into the
gateway. Sign-in goes to `/api/admin/auth/signin` on the dedicated admin
service: **one administrator account, full system access, no roles or
permissions**. It keeps JWT sessions, login history, exponential backoff and
best-effort Telegram audit in the private admin database. The account is
seeded on first start from `ADMIN_EMAIL` / `ADMIN_PASSWORD`; change it with
`docker compose exec 11_admin_authentication python -m app.provision`.

Portal admin endpoints (rate change, wallet review) accept both the dedicated
admin token and the legacy student portal admin token. 

