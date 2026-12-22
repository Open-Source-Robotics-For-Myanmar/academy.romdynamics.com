# 09_tailscale_vpn_tunnel

- `02_admin_landing_webapp` ကို public host port မှ မဖော်ထုတ်တော့ဘဲ Tailscale tailnet ထဲကနေသာ ဝင်ရောက်နိုင်အောင် `tailscale serve` (HTTPS proxy) ဖြင့် ဖော်ထုတ်သည့် container တစ်လုံးဖြစ်သည်။
- `tailscale serve` သည် tailnet-only ဖြစ်ပြီး **Tailscale Funnel ကို မဖွင့်ပါ**။
- Container သည် admin webapp ကို `http://02_admin_landing_webapp:8080` သို့ proxy လုပ်သည်။ Admin webapp ၏ nginx က `/api/admin/auth/`, `/api/admin/`, `/api/pcd/` များကို ကိုယ်တိုင် service များထံ proxy လုပ်သည်။ Public gateway တွင် `/api/admin/*` route မရှိတော့ပါ။
- `state` ကို `phase1_tailscale_state` volume တွင် သိ�မ်းသဖြင့် container restart တွင် node identity မပျောက်ပါ။

## Start (Docker Compose)

1. `.env` တွင် Tailscale auth key နှင့် hostname ထည့်ပါ (auth key ကို Git မတင်ပါနှင့်):
   ```dotenv
   TAILSCALE_AUTHKEY=tskey-auth-...
   TAILSCALE_HOSTNAME=romdynamics-academy-admin
   # optional
   TAILSCALE_SERVE_PORT=443
   TAILSCALE_SERVE_HTTPS=true
   ```
   Tailscale admin console တွင် MagicDNS နှင့် HTTPS certificates ဖွင့်ထားရမည်။ Auth key မထည့်ဘဲ interactive login လုပ်လိုပါက `TAILSCALE_AUTHKEY` လွတ်ထားပြီး container logs ထဲက URL ကို browser မှ ဖွင့်ပါ။

2. Repository root မှာ Docker Compose ဖြင့် တိုက်ရိုက် စတင်ပါ:
   ```bash
   docker compose up -d --build 09_tailscale_vpn_tunnel
   docker compose logs -f 09_tailscale_vpn_tunnel
   ```
   `09_tailscale_vpn_tunnel` သည် `02_admin_landing_webapp` နှင့် ၎င်း၏ လိုအပ်သော services များကို `depends_on` ဖြင့် အလိုအလျောက် စတင်ပေးမည်။ Stack တစ်ခုလုံးကို စတင်လိုပါက `docker compose up -d --build` ကိုသာ သုံးနိုင်ပါသည်။

3. Configuration/status စစ်ဆေးရန်အတွက်သာ service folder ရှိ `.venv` helper ကို သုံးပါ:
   ```bash
   cd 00_api_services_containers/09_tailscale_vpn_tunnel
   python3 -m venv .venv
   .venv/bin/python configure.py status
   .venv/bin/python configure.py auth-url
   .venv/bin/python configure.py serve-status
   .venv/bin/python configure.py url
   ```
   Helper သည် `docker compose` ကိုသာ ခေါ်ပြီး host ပေါ်တွင် Tailscale install မလိုပါ။ `configure.py up` သည်လည်း `docker compose up -d --build 09_tailscale_vpn_tunnel` ကို ခေါ်သည်။

4. ရလဒ် admin URL သည် ဥပမာ `https://romdynamics-academy-admin.<tailnet>.ts.net/` ဖြစ်မည်။ ထို URL ကို tailnet ထဲက device များမှသာ ဖွင့်နိုင်မည်။

## Docker requirements

Container သည် kernel TUN mode အတွက် `/dev/net/tun`, `NET_ADMIN`, `NET_RAW` လိုအပ်သည်။ Host တွင် `/dev/net/tun` မရှိပါက Compose override ဖြင့် `devices` နှင့် `sysctls` ကို ဖယ်ပြီး `TAILSCALE_USERSPACE=true` ပေးကာ userspace networking ကို သုံးပါ။
