# ROM Dynamics Academy — လုပ်ရန် TODO (မြန်မာဘာသာ)

> စစ်ဆေးသည့်ရက် — 2026-12-22  
> ဤစာရင်းကို လက်ရှိ source code (Compose, nginx, FastAPI services, Flutter web apps,
> deploy scripts, tests) ကို ဖတ်စစ်ပြီး ရေးထားသည်။ Penetration test သို့မဟုတ်
> ပြည့်စုံသော security audit မဟုတ်ပါ။ ဦးစားပေး **P0 → P1 → P2** အတိုင်း လုပ်ပါ။

## အရင်ဆုံးလုပ်ရန် အကြံပြုချက်

1. **Staging admin console နှင့် public admin API များကို ချက်ချင်းပိတ်ပါ** (P0-1)။
2. **Default/လွယ်ကူသော secret များကို production တွင် အသုံးမပြုနိုင်အောင် fail-closed
   လုပ်ပါ** (P0-2)။
3. **Admin auth/console bug များ၊ backup/restore နှင့် internal service auth ကို
   data အစစ်မသုံးမီ ပြင်ပါ** (P0-3 → P0-5)။
4. ထို့နောက် rate limit/account lifecycle/payment-entitlement/CI-monitoring ကို
   အဆင့်လိုက် ဆက်လုပ်ပါ။

---

## လက်ရှိ version တွင် ပြီးစီးပြီးသား (ပြန်လုပ်ရန်မလို)

- **UTC အချိန်**: Compose service များတွင် `TZ=UTC`; MongoDB တွင် UTC timestamp သိမ်း;
  Flutter app နှစ်ခုက browser/device local time သို့ ပြောင်းပြသည်။
- **Student/Admin auth ခွဲထားခြင်း**: `03_user_authentication` (student MongoDB) နှင့်
  `11_admin_authentication` (admin MongoDB) သီးသန့်; bcrypt hash; JWT session ID;
  logout/password change လုပ်ရင် session များ revoke ဖြစ်သည်။
- **Login lockout**: 3 ခါမှားပြီးနောက် 60 စက္ကန့်၊ ထပ်မှားတိုင်း 2 ဆတက်ပြီး
  အများဆုံး 90 ရက်အထိ စောင့်စေသည် (`shared/login_lockout.py`)။
- **Payment flow အခြေခံ**: Checkout ကို server ဘက်က course fee/rate ဖတ်ပြီး quote
  လုပ်သည်; receipt ကို PNG/JPEG ≤5MB, ≤16MP စစ်ပြီး JPEG ပြန်ညှစ်သည်;
  transaction ID duplicate index, active course payment duplicate index ရှိသည်။
- **Admin payment review**: Approve/Reject ကို atomic transition လုပ်ပြီး wallet credit,
  notification, approval record ကို idempotent အနေဖြင့် ဖန်တီးသည်။
- **My Learning နှင့် Notification**: `/api/wallet/learning`,
  `/api/wallet/notifications` နှင့် Student UI တွင် ပြသခြင်း၊ approval/rejection
  popup/inbox ရှိပြီးသား။
- **Student profile**: လက်ရှိ password အတည်ပြုပြီး profile edit; change history;
  `PUBLIC`/`PRIVATE` visibility; public directory; account ကို lock/deactivate
  လုပ်ခြင်း (hard delete မဟုတ်)။
- **Course management**: Markdown source of truth; Admin မှ course Markdown/outline
  create/edit; Mongo သို့seed/sync; video filename မှ `.mp4`, `.mkv` စသည့် extension
  ဖြုတ်ထားသည်။
- **Backup/Restore UI/API အခြေခံ**: student/admin/all backup, JSON download, restore
  endpoint ရှိသည် (သို့သော် အောက်ပါ P0-4 အချက်များ လိုနေသေးသည်)။
- **Responsive UI**: Student/Admin Flutter app နှစ်ခုလုံးတွင် design system,
  `LayoutBuilder`, responsive tests ရှိသည်။
- **Tests အခြေခံ**: `tests/phase6.py`, `tests/check_portal.py`,
  Flutter widget/responsive tests ရှိသည်။
- **Gateway/Compose အခြေခံ**: Production တွင် HTTPS 443 + HTTP→HTTPS redirect;
  production တွင် MongoDB နှင့် admin web console ကို host port မဖွင့်ထားပါ။

---

## P0 — စစ်မှန်သော user data မသုံးမီ ချက်ချင်းလုပ်ရမည်

### [ ] P0-1 — Staging/Admin access surface ကို ပိတ်ခြင်း

- **Staging admin console သည် `0.0.0.0:8080` ဖြင့် HTTP ပေါ် လုံးဝပွင့်နေသည်**
  (`compose.staging.yaml` တွင် `${ADMIN_HTTP_PORT:-8080}:8080`)။ Admin token/password
  သည် plaintext HTTP ဖြင့် သွားလာမည်ဖြစ်သောကြောင့် ချက်ချင်းပိတ်ပါ။
  - `127.0.0.1:8080:8080` သို့ပြောင်းပြီး SSH tunnel သို့မဟုတ် Tailscale/VPN မှသာ
    ဝင်ပါ။ VPS firewall/provider security group တွင် 8080 ကို ပြင်ပ에서 ပိတ်ပါ။
  - Development machine script ရဲ့ admin port ကိုလည်း လိုအပ်သလောက်သာ bind ပါ။
  - Staging တွင် စမ်းသပ်အကောင့်/sample receipt သာသုံးပါ; စစ်မှန်သော password သို့မဟုတ်
    production secret ကို မသုံးပါနှင့်။
- **Admin API များသည် public gateway မှတစ်ဆင့် ပြင်ပမှ ခေါ်နိုင်နေသည်**။
  `00_api_services_containers/00_nginx_proxy/proxy_locations.conf` သည်
  `/api/admin/auth/` နှင့် `/api/admin/` ကို production နှင့် staging နှစ်ခုလုံးတွင်
  route လုပ်ထားသည်။ Admin web container ကို host port မဖွင့်ထားသော်လည်း API
  endpoints (signin, backup/export/restore, user/payment management) ကို internet
  မှ ခေါ်နိုင်သည်။
  - Production တွင် `/api/admin/` နှင့် `/api/admin/auth/` ကို VPN/internal IP
    allowlist သို့မဟုတ် သီးသန့် internal listener ဖြင့်သာ ခေါ်နိုင်အောင် ပြင်ပါ။
  - မဖြစ်နိုင်သေးလျှင် အနည်းဆုံး nginx `limit_req`/connection limit နှင့်
    firewall allowlist ထည့်ပါ။
- Staging သည် HTTP သာဖြစ်သောကြောင့် student/admin login token များ plaintext
  ဖြင့် သွားနေသည်။ Staging ကို real data မသုံးရန် တင်းကြပ်ပါ; သို့မဟုတ် staging
  တွင်လည်း TLS/reverse proxy ထည့်ပါ။
- **စစ်ဆေးနည်း**: ပြင်ပ host မှ `curl http://<VPS-IP>:8080/` နှင့်
  `curl http://<VPS-IP>/api/admin/...` ခေါ်၍ မရကြောင်း စစ်ပါ။
  Server ပေါ်တွင် `ss -lntp` ဖြင့် binding ကို စစ်ပါ။
- **Domain/config မတူညီမှု**: `.env.example` နှင့် `deploy_staging_server.sh` တွင်
  `studentportal.romdynamics.com` ဖြစ်ပြီး README/scripts အချို့တွင်
  `studentportal.bynrobotics.com` ဖြစ်နေသည်။ စစ်မှန်သည့် staging domain တစ်ခုတည်း
  သတ်မှတ်ပြီး အားလုံးမှာ တူညီအောင်ပြင်ပါ။
- `DEPLOY.md`, `PHASE1.md`, `PHASE6.md`, README များက `./deploy.sh` ကို ညွှန်းနေသော်လည်း
  repository root တွင် `deploy.sh` မရှိပါ။ `deploy.sh` wrapper ဖန်တီးပါ သို့မဟုတ်
  documentation ကို လက်ရှိ `deploy_development_machine.sh` /
  `deploy_staging_server.sh` နှင့် ကိုက်အောင်ပြင်ပါ။

### [ ] P0-2 — Default/weak secret များကို production တွင် fail-closed လုပ်ခြင်း

- လက်ရှိတွင် default လျှို့ဝှက်ချက်များ နေရာများစွာရှိသည်:
  - `.env.example`: `MONGO_PASSWORD=dev-password-change-me`,
    `ADMIN_MONGO_PASSWORD=change-me`, `ADMIN_PASSWORD=dev-admin-password-change-me`,
    `AUTH_SECRET=dev-secret-change-me`, `ADMIN_AUTH_SECRET=dev-admin-secret-change-me`။
  - `compose.yaml`, `compose.dev-databases.yaml`, `deploy_staging_server.sh`: အလားတူ
    `${VAR:-default}` များ။
  - `03_user_authentication/app/main.py` နှင့် `11_admin_authentication/app/main.py`:
    environment variable မရှိလျှင် hardcoded dev secret ကို အသုံးပြုသည်။
  - `deploy_staging_server.sh` က `.env` မရှိလျှင် `.env.example` ကို တိုက်ရိုက်
    copy လုပ်ပြီး default admin account/password ကို auto provision လုပ်သည်။
- **လုပ်ရမည်**:
  - Service များ startup တွင် `APP_ENV=production` (နှင့် အနည်းဆုံး staging) ဖြစ်ပါက
    secret များ မရှိခြင်း၊ default စာသားပါခြင်း၊ အနည်းဆုံးအရှည်ထက် နည်းခြင်း၊
    ထပ်နေခြင်းကို စစ်ပြီး **fail closed** လုပ်ပါ (service မတက်ပါစေနှင့်)။
  - Code ထဲက hardcoded fallback secret များကို ဖြုတ်ပါ။ Production တွင် secret
    မရှိလျှင် မတက်ပါစေနှင့်။
  - `AUTH_SECRET`, `ADMIN_AUTH_SECRET`, Mongo passwords, admin password များကို
    တစ်ခုစီသီးသန့် random long value များ ဖန်တီးပါ။ Secret manager/Docker secret
    file စသည့် file-based secret ကို ဦးစားပေးပါ; env var မဖြစ်မနေသုံးလျှင်
    `docker inspect`/process env မှ မတော်တဆ မပေါက်ကြားအောင် သတိထားပါ။
  - `ADMIN_PASSWORD` ဖြင့် admin bootstrap လုပ်ပြီးနောက် env/file မှ password ကို
    ဖယ်ရှားပြီး admin password ကို လိုအပ်သလို rotate လုပ်ပါ။
  - Repo history/tracked files တွင် secret မပါကြောင်း စစ်ဆေးပါ:
    `git ls-files | grep -Ei 'env|pem|key|secret|credential'`။ `.env` နှင့်
    `.env.admin` သည် Git ignore ဖြစ်ပြီး permission `600` ဖြစ်ကြောင်း ထိန်းသိမ်းပါ။
  - JWT secret rotation လုပ်နိုင်ရန် key ID/`kid` နှင့် အဟောင်း key ကို ခေတ္တ
    ထိန်းထားနိုင်သည့် စနစ် ထည့်ပါ။

### [ ] P0-3 — Admin console/auth လက်ရှိ bug များနှင့် လုံခြုံရေး လိုအပ်ချက်များ

- **Broken endpoint**: Admin Flutter app က `GET /api/admin/telegram/status` ကို
  ခေါ်သည် (`02_admin_landing_webapp/flutter_app/lib/api_service.dart`) သို့သော်
  `12_admin_managements_api/app/main.py` တွင် ထို route မရှိပါ။ Admin console ၏
  Telegram page သည် 404 error ဖြစ်နေမည်။
  - `12` သို့မဟုတ် `08` တွင် status endpoint ထည့်ပါ; `configured`, `reviews`,
    `group_chat_id`, `admin_chat_ids` ကို Flutter model
    (`TelegramStatus.fromJson`) နှင့် ကိုက်အောင် return ပါ။
  - Bot token ကဲ့သို့ secret ကို status response တွင် မပြန်ပါနှင့်;
    endpoint ကို admin-only ထားပါ။
- **Admin logout server-side မရှိ**: `02_admin.../api_service.dart` ရဲ့
  `signOut()` သည် local token ကိုသာ ဖျက်သည်။ `POST /api/admin/auth/logout` ကို
  မခေါ်သဖြင့် token/session သည် server တွင် သက်တမ်းကုန်သည်အထိ အသုံးပြုနိုင်နေသည်။
  - Admin sign-out တွင် logout API ကို ခေါ်ပြီး session revoke လုပ်ပါ; network error
    ဖြစ်လျှင် user ကို ပြောပြပါ။
- Admin console တွင် **password change UI, session/device list/revoke, MFA** မရှိပါ။
  `11_admin_authentication` တွင် `/password` endpoint ရှိသော်လည်း UI မခေါ်ရသေးပါ။
  - Admin login အတွက် MFA (TOTP သို့မဟုတ် WebAuthn) + recovery codes ထည့်ပါ။
  - Password change UI ထည့်ပါ (လက်ရှိ password အတည်ပြုပြီး session အားလုံး revoke)။
  - Backup export/restore, payment approve/reject, user lock/unlock, PCD rate change
    စသည့် အရေးကြီးလုပ်ဆောင်ချက်များအတွက် password/MFA ပြန်လည်အတည်ပြုစေပါ။
  - Role/permission ခွဲပါ (ဥပမာ support, payment reviewer, system admin) —
    လက်ရှိတွင် admin တစ်ဦးတည်း full access ဖြစ်သည်။
- **Admin lockout DoS**: Admin sign-in ကို email တစ်ခုတည်းအပေါ် lockout လုပ်ထားသဖြင့်
  တစ်ဦးက admin email ကို မှားသော password များဖြင့် ထပ်ခါတလဲလဲ ပို့လျှင် admin ကို
  90 ရက်အထိ ပိတ်ထားနိုင်သည်။
  - Account lockout ကို အကန့်အသတ်ထားပြီး IP/device/subnet-based rate limit ကို
    အဓိကထားပါ။ Admin lockout ဖြစ်လျှင် alert ပို့ပြီး အလျင်အမြန် ပြန်ဖွင့်နိုင်သော
    လုပ်ထုံးလုပ်နည်း ထားပါ။
- Admin token ကို browser `shared_preferences` (web တွင် localStorage) တွင် သိမ်း
  ထားသည်။ XSS ဖြစ်လျှင် token ခိုးနိုင်သည်။
  - အနည်းဆုံး CSP ကို တင်းကြပ်စွာထည့်ပါ (P1-5); ဖြစ်နိုင်လျှင် HttpOnly +
    Secure + SameSite cookie/BFF သို့ပြောင်းပါ; access TTL ကို တိုပြီး refresh
    rotation ထည့်ပါ။
- FastAPI default `/docs`, `/redoc`, `/openapi.json` များသည် gateway routing
  ကြောင့် `/api/auth/docs`, `/api/admin/docs` စသည်ဖြင့် ပြင်ပမှ ရောက်နိုင်နေသည်။
  Production တွင် docs/openapi ကို ပိတ်ပါ သို့မဟုတ် internal-only လုပ်ပါ။
- Admin sign-in error message နှင့် lockout response မှ account existence ကို
  တိုက်ရိုက်မပေါက်ကြားစေရန် စစ်ပါ။

### [ ] P0-4 — Backup/Restore လုံခြုံရေးနှင့် ယုံကြည်စိတ်ချရမှု

- လက်ရှိ backup သည် Extended JSON အဖြစ် `phase1_admin_backups` volume တွင်
  plaintext သိမ်းပြီး browser သို့ တိုက်ရိုက် download လုပ်နိုင်သည်။ Backup တွင်
  password hash, session, PII, payment/receipt path, audit data များ ပါသည်။
- **လုပ်ရမည်**:
  - Backup ကို at-rest encryption (ဥပမာ age/GPG/KMS envelope) ဖြင့် သိမ်းပါ;
    download/export ကို password/MFA ဖြင့် ပြန်အတည်ပြုပြီး audit log မှတ်ပါ။
  - Backup volume/directory permission ကို ကန့်သတ်ပါ; container ကို root မဟုတ်ဘဲ
    run ပါ (P1-6)။ Disk quota၊ backup retention (ဥပမာ daily 7, weekly 4),
    off-site encrypted copy နှင့် backup မအောင်မြင်လျှင် alert ထည့်ပါ။
  - Receipt image folder (`assets_storage`) သည် Mongo backup ထဲ မပါသဖြင့်
    သီးသန့် encrypted backup/restore လုပ်ငန်းစဉ် ထည့်ပါ။
  - **Restore မလုပ်မီ** file size ကန့်သတ်ချက်၊ JSON schema/collection name allowlist၊
    checksum နှင့် မိမိရွေးထားသော database (student/admin) နှင့် ကိုက်ညီမှုကို
    စစ်ပါ။
  - လက်ရှိ restore သည် collection တစ်ခုစီကို `delete_many({})` လုပ်ပြီး
    ပြန်ထည့်သဖြင့် အလယ်မှာရပ်လျှင် data ပျက်နိုင်သည်။ Pre-restore snapshot
    ယူပြီး atomic rename/swap သို့မဟုတ် transaction/rollback နည်းလမ်းသုံးပါ။
  - Backup တွင် မပါသော collection များကို ဖျက်မလား ထားမလား ရှင်းလင်းစွာ
    သတ်မှတ်ပါ။ လက်ရှိတွင် မပါသော collection များ ဆက်ရှိနေမည်။
  - Restore ကို password/MFA + typed confirmation ဖြင့် အတည်ပြုစေပါ။
  - မှားယွင်းသော JSON, မတူညီသော database၊ ကြီးလွန်းသော file၊ restores အလယ်တွင်
    ပြတ်တောက်ခြင်း စသည့် negative tests ထည့်ပါ; လုပ်ငန်းသုံးမတိုင်မီ restore
    drill လုပ်ပြီး RPO/RTO ကို မှတ်တမ်းတင်ပါ။

### [ ] P0-5 — Service-to-service auth နှင့် authorization boundary

- **`05_students_wallet` ၏ `POST /internal/telegram/{payment_id}` တွင် auth မရှိ**။
  `telegram_user_id` မပါလျှင် configured admin chat ID ပထမခုကို actor အဖြစ်
  အလိုအလျောက်သုံးပြီး payment ကို approve/reject လုပ်သည်။ Gateway က
  `/api/wallet/internal/` ကို 404 ပေးထားသော်လည်း Compose network အတွင်းရှိ
  container တစ်ခုခုက တိုက်ရိုက်ခေါ်နိုင်သည်။
  - Internal secret/HMAC သို့မဟုတ် mTLS/service token လိုအပ်ပါ; secret မမှန်လျှင်
    401/403။ `telegram_user_id` မပါလျှင် reject လုပ်ပါ (default actor မသုံးပါနှင့်)။
  - `05_students_wallet/README.md` က "separate secret" ရှိသည်ဟု ဆိုသော်လည်း code
    တွင် မရှိပါ; documentation ကို code နှင့်ကိုက်အောင် ပြင်ပါ။
- **`08_telegram_bot_monitoring_api_logs` ၏ `/notify` နှင့် `/payment` တွင် auth
  မရှိ**။ Compose network အတွင်းရှိ မည်သည့် container မဆို admin group သို့
  စိတ်ကြိုက် message/ပုံ ပို့နိုင်သည်။
  - Service-to-service shared secret/HMAC ထည့်ပါ; `/payment` image base64 အရှည်နှင့်
    အမျိုးအစားကို ကန့်သတ်ပါ; rate limit ထည့်ပါ။
  - Compose network ကို service အလိုက် segment/egress control လုပ်ပါ။
  - `/api/telegram-bot/health` သည် public ဖြစ်ပြီး bot configured/reviews status
    ပြသည်။ လိုအပ်ရုံသာ ပြန်ပို့ပါ သို့မဟုတ် internal-only လုပ်ပါ။
- **Admin identity နှစ်မျိုး ရှိနေခြင်း**:
  - `03_user_authentication.app.provision_admin` က student DB ထဲတွင် `role=ADMIN`
    user ဖန်တီးနိုင်ပြီး `04`/`05`/`07` ၏ `admin()` dependency က portal admin token
    ကို လက်ခံသည်။ ဒါဟာ dedicated admin (`11`) နှင့် ရောထွေးနိုင်ပြီး လုံခြုံရေး
    အားနည်းချက်/မတော်တဆ အခွင့်အရေးပေးမှု ဖြစ်နိုင်သည်။
  - Portal admin လမ်းကြောင်းကို ဖယ်ရှားပါ သို့မဟုတ် အလွန်တင်းကြပ်စွာ
    ကန့်သတ်ပြီး documentation မှတ်ပါ။ `12` ၏ `AUTH_SERVICE_URL` default ကို
    `03` မဟုတ်ဘဲ `11` ဖြစ်အောင် ပြင်ပါ / env မရှိလျှင် fail closed လုပ်ပါ။
  - `05_students_wallet.decide()` ရဲ့ `if payment.get("user_id") == admin_id`
    သည် admin DB id နှင့် student DB id ကို တိုက်ရိုက်နှိုင်းယှဉ်နေသည်။ ID နှစ်ခု
    မတူညီသော sequence ဖြစ်သဖြင့် admin id 1 နှင့် student id 1 ကို မှားယွင်း
    "ကိုယ့်ငွေကိုယ်အတည်ပြုမရ" ဟု ပိတ်နိုင်သည်။ Actor ကို `admin:<id>` /
    `student:<id>` စသည့် namespace ခွဲပြီး audit/approval record တွင် မှတ်ပါ။
- `12_admin_managements_api` ရဲ့ `POST /payments/{id}/review` နှင့်
  `05_students_wallet` ရဲ့ `/reviews/{id}` တွင် payment review logic နှစ်နေရာ
  ထပ်နေသည်။ တစ်ခုတည်းသော service/shared module သို့ စုစည်းပြီး concurrency/
  idempotency test များ တူညီအောင် လုပ်ပါ။
- `03 /signup` နှင့် `12 /users/{id}/approve` တို့က `email_verified_at` ကို
  သတ်မှတ်သော်လည်း auth/checkout တို့ကို အမှန်တကယ် မစစ်ဆေးပါ။ Email
  verification လုပ်မလား၊ မလိုဘူးလား ဆုံးဖြတ်ပြီး တစ်သမတ်တည်း လုပ်ပါ။

---

## P1 — ဆက်လက်လုပ်ဆောင်ရမည့် implementation နှင့် hardening

### [ ] P1-1 — Rate limit, lockout နှင့် abuse ကာကွယ်ခြင်း

- လက်ရှိ lockout သည် **email တစ်ခုတည်း** ကို အခြေခံသဖြင့် မည်သူမဆို သိထားသော
  student/admin email ကို ထပ်ခါတလဲလဲ မှားပို့၍ 90 ရက်အထိ ပိတ်ထားနိုင်သည်
  (account lockout DoS)။
  - IP/device/subnet-based rate limit ကို အဓိကထားပြီး account lockout ကို
    ခဏတာ/အကန့်အသတ်ဖြင့်သာ ထားပါ; admin alert + unlock လုပ်နည်း ထားပါ။
  - Database `login_lockouts`/`admin_login_lockouts` မှ expired record များကို
    TTL/cleanup လုပ်ပါ။
- `POST /api/auth/signup`, `/api/auth/signin`, `/api/auth/reset-password`,
  `/api/auth/password-help`, `/api/payments/{id}/submit`, `/api/payments/checkout`
  နှင့် `/api/admin/auth/signin` တို့အတွက် per-IP + per-account velocity limit၊
  request body size/time limit ထည့်ပါ။ Nginx တွင် `limit_req`/`limit_conn` ထည့်ပါ။
- `POST /api/auth/password-help` သည် user တစ်ဦးလျှင် 15 မိနစ်တစ်ခါ ကန့်သတ်ထားသော်လည်း
  global/IP limit မရှိပါ။ များလွန်းသော request များ၊ Telegram spam များ ကာကွယ်ပါ။
  Email ရှိ/မရှိ မပေါက်ကြားစေရန် response ကို တူညီအောင်ထားပါ (လက်ရှိ 202
  accepted ပြန်ပြီး မရှိလျှင် ဘာမှမလုပ်ခြင်းမှာ ကောင်းသည်)။
- Checkout တစ်ခါတိုင်း `DRAFT` doc အသစ်ဖန်တီးနိုင်ပြီး limit/expiry မရှိသဖြင့်
  doc အများအပြား ဖန်တီးနိုင်သည်။ Active draft limit, quote expiry (ဥပမာ 24h),
  stale draft cleanup ထည့်ပါ။
- `03`/`11` ၏ failed-login Telegram notification များသည် sync ဖြစ်ပြီး brute-force
  ဖြစ်လျှင် Telegram spam/response delay ဖြစ်နိုင်သည်။ Audit notification ကို
  async outbox/queue + dedupe/rate limit ဖြင့် ပို့ပါ; auth response ကို Telegram
  ပေါ်မမူတည်စေပါနှင့် (လက်ရှိ timeout 4s ကြောင့် response နှေးနိုင်သည်)။
- Telegram callback review သည် button တစ်ချက်နှိပ်ရုံဖြင့် approve/reject
  ဖြစ်သည်။ Amount/course အတိုကောက်ပြပြီး အတည်ပြုနှစ်ဆင့် သို့မဟုတ်
  confirmation ထည့်ပါ; callback replay/idempotency ကို ဆက်စစ်ပါ။

### [ ] P1-2 — Account lifecycle, password reset နှင့် verification

- **Email sender မရှိသေးပါ**: `00_api_services_containers/10_email_sender`
  သည် အလွတ်ဖြစ်နေသည်။ လက်ရှိ `reset-password` သည် email + လက်ရှိ password လိုအပ်ပြီး
  မေ့သွားသော password အတွက် `password-help` က staff ထံ request မှတ်ထားရုံသာ ဖြစ်သည်။
  - Email သို့မဟုတ် verified phone မှတစ်ဆင့် single-use, သက်တမ်းတို reset token
    ပို့သော forgot-password flow ကို ဖန်တီးပါ; token ကို hash လုပ်သိမ်း၊ တစ်ခါသုံး၊
    password ပြောင်းလျှင် အားလုံး session revoke၊ rate limit ထည့်ပါ။
  - Email verification flow (signup verification သို့မဟုတ် admin approve) ကို
    လိုအပ်မှုနှင့်အညီ အကောင်အထည်ဖော်ပါ။
  - Google login/email sender ကို နောက်ပိုင်းတွင် လုပ်မည်ဆိုလျှင်
    `03_user_authentication/README.md` ကို လက်ရှိ behavior နှင့် ကိုက်အောင် ပြင်ပါ။
- **`03 PUT /profile` ပြဿနာများ**:
  - `email` ကို ပြောင်းလဲသည့်အခါ verification မလုပ်ပါ; reserved `ADMIN_EMAIL` ကို
    student တစ်ဦးက profile edit မှ တိုက်ရိုက်ယူနိုင်သေးသည် (signup တွင်သာ ပိတ်ထားသည်)။
    Reserved email ကို update တွင်လည်း ပိတ်ပါ၊ email verification လုပ်ပါ။
  - Field အများအပြား update လုပ်သည့်အခါ တစ်ခုချင်းစီ update/insert ဖြစ်ပြီး
    transaction မဟုတ်သဖြင့် အလယ်မှာရပ်လျှင် partial update ဖြစ်နိုင်သည်။
    Transaction သို့မဟုတ် atomic update သုံးပါ။
  - `new_password` သည် လက်ရှိ password နှင့် တူညီခွင့်ပြုနေသေးသည်; မတူညီရန် စစ်ပါ။
  - Password policy အနည်းဆုံး 8 bytes သာ ဖြစ်သည်။ Breached/common password စစ်ဆေးမှု၊
    Argon2id သို့မဟုတ် bcrypt cost review စသည့် ခေတ်မီ password storage ကို
    စဉ်းစားပါ (bcrypt 72-byte limit ကို ဆက်ထိန်းပါ)။
- **Delete account မူဝါဒ**:
  - UI တွင် "Delete account" ဟုခေါ်သော်လည်း API က `is_active=false` လုပ်ပြီး
    data အားလုံး သိမ်းထားသည်။ Deactivate နှင့် permanent delete ကို ခွဲပါ။
  - User ရဲ့ consent၊ ဥပဒေ/ဘဏ္ဍာရေး သိမ်းဆည်းရမည့်ကာလ၊ PII anonymize/delete
    မည့်အချိန်၊ ပြန်လည်အသက်သွင်းနိုင်သည့် ကာလ၊ audit/transaction မှတ်တမ်း
    ဘယ်လောက်ကြာ သိမ်းမည်ကို သတ်မှတ်ပြီး UI/API/privacy notice တစ်သမတ်တည်း
    အကောင်အထည်ဖော်ပါ။
  - `close_account()` ရဲ့ filter `{"id": ..., "is_active": True}` နှင့်
    `closed_at` behavior ကို စစ်ပြီး admin unlock/reactivate လုပ်လျှင်
    `closed_at` နှင့် သက်ဆိုင်ရာ field များကို သန့်ရှင်းအောင် စီမံပါ။
- `SignupRequest` တွင် `full_name` ကို email ပုံစံ ခွင့်မပြုသင့်ပါ (profile update
  မှာ ပိတ်ထားပြီး signup မှာ မပိတ်ထားပါ)။ Username နှင့် email ကို UI တွင်
  မရောစေပါနှင့်; legacy fallback `email.partition("@")[0]` ကို သတိထားပါ။

### [ ] P1-3 — Payment/Wallet/Entitlement စီးပွားရေးလုပ်ငန်းစဉ် ရှင်းလင်းခြင်း

- **လက်ရှိ behavior နှင့် documentation မကိုက်ညီမှု**:
  - `PHASE6.md` တွင် approval သည် PCD credit ထည့်သော်လည်း wallet မှ ငွေဖြတ်ခြင်း
    သို့မဟုတ် course access ကို အလိုအလျောက်မပေးဟု ဆိုထားသည်။
  - သို့သော် လက်ရှိ code တွင် `05 /wallet/learning` က `APPROVED` payment ကို
    My Learning အဖြစ် ပြသပြီး `04 check_available()` က ထို course ကို ထပ်ဝယ်ခွင့်
    မပြုတော့ပါ။ ဆိုလိုသည်မှာ approval သည် access ပေးသလို ဖြစ်နေသည်။
  - **ဆုံးဖြတ်ရမည်**: PCD သည် course ဝယ်ရန် wallet debit ဖြစ်မလား၊ approval က
    PCD credit ပေးရုံသာလား၊ course access/entitlement ကို ဘယ်အချိန်ပေးမလား။
    Business rule ကို ရှင်းလင်းစွာ သတ်မှတ်ပြီး API/UI/docs အားလုံး တစ်သမတ်တည်း
    ပြင်ပါ။
  - Payment `mode` (single/monthly/module) အလိုက် entitlement, expiry, refund/cancel,
    duplicate approval မဖြစ်စေရန် တစ်ခုတည်းသော entitlement collection/service ထည့်ပါ။
- `04` checkout/submit နှင့် `05` review တွင် `float` ဖြင့် PCD/MMK တွက်ချက်သည်။
  ငွေကြေးအတွက် `Decimal` (သို့မဟုတ် integer minor unit) ကို အစမှအဆုံးသုံးပြီး
  rounding rule ကို test လုပ်ပါ။
- Receipt upload တွင် `transaction_id` case/whitespace normalize လုပ်ပါ (ဥပမာ
  `tx-1` နှင့် `TX-1` duplicate မဖြစ်စေရန်); rejected/old receipt file များအတွက်
  retention/cleanup policy ထားပါ။ Receipt upload တွင် scan/antivirus မလိုအပ်သော်လည်း
  image re-encode ကောင်းပြီး size limit ကို ဆက်ထိန်းပါ။
- `07 /rate` ပြောင်းလဲမှုကို audit log (actor, old/new rate, IP) မှတ်ပါ;
  rate change နှင့် payment approval ကို least privilege/re-auth အောက်တွင် ထားပါ။
- `05 /wallet/` balance ကို payment row များမှ တွက်ချက်နေသည်ဖြစ်၍ ledger entry
  နှင့် balance အမြဲကိုက်ညီကြောင်း reconciliation/check test ထည့်ပါ။

### [ ] P1-4 — Course content/My Learning/Progress ကို အမှန်တကယ် access control လုပ်ခြင်း

- လက်ရှိတွင် actual lesson/video content API/player/progress မရှိသေးပါ။
  `00_api_services_containers/06_student_learning_progress` သည် အလွတ်ဖြစ်ပြီး
  `/api/courses/{slug}` သည် outline နှင့် lesson names များကို public ပေးထားသည်။
  My Learning သည် UI/status filter အနေဖြင့်သာ ရှိသည်။
  - Course ဝယ်ထားသော/entitlement ရှိသော user ကိုသာ lesson/video URL သို့မဟုတ်
    streaming token ပေးသော protected endpoint ဖန်တီးပါ။
  - Unauthenticated/unauthorized user က API တိုက်ရိုက်ခေါ်၍ content/receipt မရနိုင်ကြောင်း
    test လုပ်ပါ။ Signed/expiring URL, private object storage, download limit စဉ်းစားပါ။
  - Lesson progress (watched/completed/resume) ကို user-specific collection/API/UI
    ဖြင့် သိမ်းပါ; progress update authorization ကို စစ်ပါ။
  - Public catalogue တွင် full outline ပြမလား (marketing) သို့မဟုတ် lesson title
    များကို paid user အတွက်သာ ပြမလား ဆုံးဖြတ်ပါ။
- Course Markdown ကို Admin မှ edit လုပ်နေစဉ် concurrency/optimistic locking
  မရှိသဖြင့် နှစ်ဦးတစ်ပြိုင်နက် edit လျှင် တစ်ဦး၏အပြောင်းအလဲ ပျောက်နိုင်သည်။
  Version/revision check နှင့် atomic write/rollback ကို ပိုမိုခိုင်မာစေပါ။

### [ ] P1-5 — Nginx, browser နှင့် API security headers

- Gateway (`00_nginx_proxy`) နှင့် static app nginx များတွင် လက်ရှိ
  `X-Content-Type-Options`/`Referrer-Policy` ကို static app တွင်သာ ထည့်ထားသည်။
  - Production တွင် HSTS (`Strict-Transport-Security`), CSP (Flutter web wasm/canvaskit
    နှင့် ကိုက်ညီအောင် စမ်းပြီးသတ်မှတ်ပါ), `X-Frame-Options: DENY` သို့မဟုတ် CSP
    `frame-ancestors 'none'`, `Permissions-Policy` ထည့်ပါ။
  - TLS 1.2/1.3 ကို ဆက်ထိန်းပြီး certificate expiry monitoring/renewal automation
    ထည့်ပါ; production HTTP→HTTPS redirect ကို အတည်ပြုပါ။
  - `proxy_read_timeout 180s` ကဲ့သို့ ရှည်သော timeout များကို လိုအပ်သည့် endpoint
    (backup/export စသည်) တွင်သာ ထားပါ; ကျန်အတွက် ပိုတိုအောင်ထားပါ။
  - `/api/telegram-bot/health` ပြင်ပ public/internal endpoint များကို လိုအပ်သလောက်
    ကန့်သတ်ပါ။
- Browser token storage (P0-3) နှင့် CSP ကို တွဲစဉ်းစားပါ။ Third-party script
  များ မထည့်ပါနှင့်; Flutter build output ကို SRI/CSP နှင့် ကိုက်ညီအောင် စမ်းပါ။
- API input validation:
  - `08 /notify` ရဲ့ `metadata` dict နှင့် `08 /payment` ရဲ့ `image` string အရှည်
    ကန့်သတ်ပါ။
  - `12 /users?q=` အရှည် ကန့်သတ်ပါ; pagination/cursor ထည့်ပါ (P2).
  - `03 HelpRequest.email` ကို email format validation ထည့်ပါ။
  - Error responses တွင် stacktrace/secrets/DB URI/Telegram token မပါစေရန်
    exception handler နှင့် log redaction စစ်ပါ။

### [ ] P1-6 — Container, deploy script နှင့် infrastructure hardening

- အောက်ပါ Dockerfile များသည် **root user** ဖြင့် run နေသည်:
  `03_user_authentication`, `11_admin_authentication`, `12_admin_managements_api`။
  - Non-root `USER` ဖန်တီးသုံးပါ; `12` ၏ `/backups` နှင့် `/course_data` permission
    ကို ကိုက်ညီအောင် ပြင်ပါ။
  - Compose တွင် `read_only: true` (လိုအပ်သော tmpfs/volume ဖြင့်),
    `cap_drop: [ALL]`, `security_opt: [no-new-privileges:true]`, memory/CPU limit
    ထည့်နိုင်သလောက် ထည့်ပါ။
- `12_admin_managements_api` ၏ build တွင် `network: host` သုံးထားသည် (မလိုအပ်ပါ);
  ဖယ်ရှားပါ။ Base image များကို digest pin လုပ်ပါ; `12` ၏ requirements က
  `>=` range ဖြစ်နေသဖြင့် version pin/hash လုပ်ပါ။
- `compose.yaml` တွင် source code bind mount များ (`shared/*.py`, `seed_courses.py`,
  payment images, `course_data:rw`, `assets_storage`) ရှိသည်။ Production တွင်
  လိုအပ်သော mount ကိုသာ read-only ဖြင့်ထားပါ; `course_data` rw mount သည်
  container compromise ဖြစ်လျှင် host/repo file ကို ပြင်နိုင်သည်ကို သတိထားပါ။
- Mongo/backup/assets volume များအတွက် permission နှင့် disk quota သတ်မှတ်ပါ;
  `assets_storage` host directory owner/permission (`UPLOAD_UID/GID`) ကို deploy
  script တွင် စစ်ပါ။
- `deploy_staging_server.sh` သည် staging DB content များကို development DB သို့
  copy လုပ်ပြီး network နှစ်ခုကို ချိတ်ဆက်သည်။ Staging မှာ စစ်မှန် user data
  ရှိလာပါက development သို့ PII/password hash များ ကူးသွားနိုင်သည်။
  - Copy မလုပ်မီ environment/data sensitivity ကို စစ်ပါ; staging/production
    network နှင့် volume များကို သီးခြားထားပါ; `sudo -E` ဖြင့် secret env များ
    process list ထဲ မပေါက်ကြားအောင် သတိထားပါ။
  - Staging deploy တွင် default admin password auto provision မလုပ်ပါနှင့်;
    secret မသတ်မှတ်ထားလျှင် script ကို ရပ်ပါ။
- `03_admin_management_telegram_bot` နှင့် `10_email_sender` folder/Dockerfile များ
  အလွတ်ဖြစ်နေသည်; မသုံးတော့လျှင် ဖယ်ရှားပါ သို့မဟုတ် implement လုပ်မည့်
  scope ကို documentation တွင် ရှင်းပါ။

### [ ] P1-7 — Audit log, monitoring နှင့် incident response

- Admin လုပ်ဆောင်ချက်များအတွက် centralized append-only audit log မရှိသေးပါ။
  - User lock/approve/unlock, payment review, PCD rate change, course Markdown edit,
    backup create/download/export/restore, admin login/logout/password change စသည်တို့ကို
    actor type/id, action, target, before/after (လိုအပ်သလောက်), IP, user agent,
    result, timestamp ဖြင့် မှတ်ပါ။ Password, bearer token, Telegram bot token,
    receipt image/PII အပြည့်အစုံ မမှတ်ပါနှင့်။
- လက်ရှိ login_history/profile_changes/payment_approvals များသည် audit အစိတ်အပိုင်း
  ဖြစ်သော်လည်း တစ်ခုတည်းသော audit trail မဟုတ်ပါ။ Log retention/access control
  သတ်မှတ်ပါ။
- Structured logging + request ID + secret redaction ထည့်ပါ; log များတွင် email/IP
  ကဲ့သို့ PII များ ဘယ်လောက်ထိန်းရမည် ဆုံးဖြတ်ပါ။
- Alert ပို့ရမည့် အခြေအနေများ: API 5xx, login lockout များလာခြင်း, backup မအောင်မြင်ခြင်း,
  disk/volume ပြည့်ခြင်း, MongoDB/auth/Telegram service down, certificate expiry,
  receipt upload/storage error, restore failure။ Alert channel နှင့် on-call/owner
  သတ်မှတ်ပါ။
- Incident playbook: secret rotate, admin session အားလုံး revoke, backup မှ restore,
  user notification, provider/authority report လုပ်ရမည့် အခြေအနေများ။
- Healthcheck များကို real readiness check ဖြစ်အောင် ပြင်ပါ; `12 /health` သည်
  Mongo/auth/backup dir ကို မစစ်သေးပါ။

---

## P2 — Data lifecycle, စွမ်းဆောင်ရည်, ထိန်းသိမ်းရေး, CI

### [ ] P2-1 — Retention နှင့် cleanup

- အောက်ပါ collection/data များအတွက် retention သတ်မှတ်ပြီး TTL/cleanup job ထည့်ပါ:
  expired `auth_sessions`/`admin_sessions`, `login_history`/`admin_login_history`,
  old `profile_changes`, `password_help_requests`, `notifications`,
  expired lockout records, stale `DRAFT`/old `PENDING` payments, rejected receipts,
  old backups။
- User data export/delete request လုပ်ငန်းစဉ်နှင့် privacy notice တွင် ဖော်ပြချက်
  များကို code behavior နှင့် ကိုက်ညီအောင်ပြင်ပါ။
- Backup retention/off-site/restore drill ကို schedule ဖြင့် လုပ်ပါ။
- `counters`/indexes များကို audit လုပ်ပြီး မလိုအပ်သော duplicate index များ မထားပါနှင့်။

### [ ] P2-2 — Pagination, index နှင့် performance

- `12 /users` (limit 200, `q` အရှည်မကန့်သတ်), `12 /payments` (limit 200),
  `03 /directory` (limit 100), `05 /wallet/` (payment history အားလုံး),
  `12 /users/{id}` (payments အားလုံး) တို့ကို cursor/limit pagination ထည့်ပါ။
- Query pattern အလိုက် index စစ်ပြီး `explain()`/load test လုပ်ပါ; Mongo connection
  pool/timeout ကို service တစ်ခုစီအတွက် စစ်ပါ။
- Receipt storage (`assets_storage`) disk usage, backup size, Mongo volume size ကို
  စောင့်ကြည့်ပြီး quota/alert ထည့်ပါ။
- Flutter web build (`public/`) သည် generated files ဖြစ်သဖြင့် source နှင့်
  မကွဲပြားစေရန် CI တွင် build check လုပ်ပါ; repository size နှင့် build time ကို
  စီမံပါ။

### [ ] P2-3 — CI/CD နှင့် testing

- လက်ရှိ CI pipeline မရှိပါ။ Pull request တိုင်း:
  - Python lint/type/unit tests နှင့် `tests/phase6.py` (isolated temp Project,
    real data မသုံးရ);
  - Student/Admin `flutter analyze`, `flutter test`;
  - `docker compose config --quiet` (APP_ENV staging/development/production);
  - secret scanning, dependency vulnerability scan, Docker image scan, SBOM;
  - generated web build ကို ပြန်စစ်ခြင်း။
- Negative/security tests ထပ်ဖြည့်ပါ:
  - unauthenticated, student-vs-admin, cross-user resource, inactive/closed account,
    expired/revoked token;
  - concurrent payment review/credit (double approval မဖြစ်ကြောင်း);
  - `05 /internal/telegram` ကို auth မပါခေါ်လျှင် reject ဖြစ်ကြောင်း;
  - Telegram callback from/chat allowlist, malformed callback, replay;
  - backup invalid/oversize/wrong database, interrupted restore, restore rollback;
  - rate limit/lockout abuse နှင့် admin lockout recovery;
  - production config တွင် default secret မရှိကြောင်း / fail-closed test;
  - API docs disabled/restricted, security headers, CORS/HTTP method checks။
- CI/CD deploy အတွက် image tag/digest နှင့် commit SHA ကို ချိတ်ပါ;
  rollback လုပ်နည်းနှင့် staging → production promotion စည်းမျဉ်း သတ်မှတ်ပါ။
- Flutter build script များတွင် `android_app_builder` image tag ကို digest
  pin/လိုအပ်သည့် version သတ်မှတ်ပါ; build artifact ကို reproducible ဖြစ်စေပါ။

### [ ] P2-4 — Documentation ကို code နှင့် ကိုက်ညီအောင်ပြင်ခြင်း

- `PHASE1.md` တွင် `06_telegram_bot...` ဟူသော အဟောင်း service အမည်၊ `/docs`
  public endpoint စသည်များ ရှိသည်။
- `02_admin.../api_service.dart` ရဲ့ comment "Fresh plain-SQL export" သည်
  MongoDB JSON export ဖြစ်နေသည်။
- `05_students_wallet/README.md` ၏ "separate secret" claim ကို code နှင့်ကိုက်အောင်
  ပြင်ပါ။
- `00_nginx_proxy/README.md` တွင် admin/API routes အားလုံး public ဖြစ်နေသည့်
  အခြေအနေနှင့် production admin access plan ကို ရှင်းလင်းစွာ ရေးပါ။
- `DEPLOY.md`/scripts/docs ရဲ့ `deploy.sh` နှင့် staging domain မကိုက်ညီမှုကို ပြင်ပါ။
- Backup/restore, retention, incident response, admin roles/MFA တို့အတွက်
  operator runbook ရေးပါ။

---

## P3 — နောက်ပိုင်းတွင် လုပ်ရန် product features (လိုအပ်မှု အတည်ပြုပြီးမှ)

- Student အချင်းချင်း ဆက်သွယ်စကားပြောခြင်း/block/report (လက်ရှိတွင်
  PUBLIC directory သာရှိပြီး messaging မရှိသေးပါ)။
- Actual lesson/video player, learning progress/resume, certificate/quiz စသည်
  (P1-4 နှင့် တွဲလုပ်ပါ)။
- Email sender/verification/forgot-password (P1-2)။
- Google account login (လိုအပ်ပါက) နှင့် account linking။
- Admin Android app/VPN tunnel စနစ်၊ Myanmar jump server (NEXT_PROMPT တွင်
  ဖော်ပြထားသော်လည်း လက်ရှိ repo တွင် မပါသေးပါ)။
- Admin Telegram bot သီးသန့် container (`03_admin_management_telegram_bot`) နှင့်
  user list Excel export (လိုအပ်ပါက)။
- Admin dashboard analytics/export, audit log viewer, bulk actions။

---

## အကြံပြု လုပ်ဆောင်သည့် အစီအစဉ်

1. **ချက်ချင်း (ယနေ့/ဒီတပတ်)**: P0-1 (staging/admin port ပိတ်) + P0-2 (secret fail-closed
   နှင့် default password ဖယ်ရှား) + P0-3 (missing Telegram status route, admin logout,
   admin API exposure)။
2. **data အစစ်မသုံးမီ**: P0-4 backup/restore hardening + P0-5 internal auth/dual admin/ID
   collision + P1-1 lockout abuse + P1-6 root container/deploy script ။
3. **public launch မတိုင်မီ**: P1-2 account lifecycle/email reset + P1-3 payment/entitlement
   business rule + P1-4 protected course content + P1-5 headers/docs + P1-7 audit/alerts။
4. **ပြီးနောက်**: P2 CI/retention/pagination/docs + P3 product features။

## စစ်ဆေးရန် အသုံးဝင်သော command များ

```bash
# Compose config များ မှားနေခြင်းရှိမရှိ
docker compose config --quiet
APP_ENV=development docker compose config --quiet
APP_ENV=production docker compose config --quiet

# Staging/Admin port binding စစ်ရန် (ပြင်ပမှလည်း စစ်ပါ)
ss -lntp
curl -I --max-time 5 http://<host>:8080/
curl -i --max-time 5 http://<host>/api/admin/summary

# Repo ထဲ secret မပါကြောင်း
git ls-files | grep -Ei '(^|/)(\.env|.*\.(pem|key|p12|crt)|secret|credential)'

# Tests (isolated temp containers, real data မသုံးရ)
python3 tests/phase6.py
(cd 01_student_landing_webapp/flutter_app && flutter test && flutter analyze --no-fatal-infos)
(cd 02_admin_landing_webapp/flutter_app && flutter test && flutter analyze --no-fatal-infos)
```

> မှတ်ချက် — P0 အားလုံးပြီးမချင်း real student data၊ real payment receipt နှင့်
> production secret များကို staging/production တွင် မသုံးပါနှင့်။
