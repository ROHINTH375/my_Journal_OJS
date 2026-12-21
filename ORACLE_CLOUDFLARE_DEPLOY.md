# Deploying Crossfield (`crossfieldjournal.org`) on Oracle Cloud + Cloudflare (\$0/month)

## Stack Map
- **Frontend (`my_Journal_FE`)** → **Cloudflare Pages** (Free) → `https://crossfieldjournal.org`
- **OJS (`my_Journal_OJS`)** → **Oracle Always-Free `VM.Standard.E2.1.Micro` (`amd64`)** (Free) → `https://ojs.crossfieldjournal.org`
- **Backend (`my_Journal_BE`)** → **Render (Free)** + **MongoDB Atlas (Free M0)** *(or 2nd Oracle `E2.1.Micro`)* → `https://api.crossfieldjournal.org`
- **HTTPS & Routing** → **Cloudflare Tunnel (`cloudflared`)** on the Oracle VM (no OCI firewall ports 80/443 needed)

---

## 1. Domain & DNS (Cloudflare)
1. Verify your domain registration email from Hostinger.
2. Add `crossfieldjournal.org` to **Cloudflare (Free plan)** and update Hostinger's nameservers to the two `*.ns.cloudflare.com` nameservers.

---

## 2. Oracle Cloud VM (OJS)
1. Create an **Always-Free** Ubuntu 24.04 instance with shape **`VM.Standard.E2.1.Micro`** (`x86_64` / `amd64`, required by `pkpofficial/ojs:lts`).
2. SSH into the VM and run:
   ```bash
   git clone https://github.com/ROHINTH375/my_Journal_OJS.git
   cd my_Journal_OJS
   chmod +x deploy-oracle.sh
   ./deploy-oracle.sh
   ```
3. Run the OJS CLI installer (use `DB_PASS` printed in `.env`):
   ```bash
   docker exec -it pkp_app_crossfield php /var/www/html/tools/install.php
   ```
   - Primary locale: `en` | Additional: *(blank)* | Files dir: `/var/www/files`
   - Driver: `mysqli` | Host: `db` | User: `pkp` | DB name: `pkp` | OAI ID: `ojs.crossfieldjournal.org` | Beacon: `n`
4. Verify `volumes/config/pkp.config.inc.php` has:
   ```ini
   base_url = "https://ojs.crossfieldjournal.org"
   allowed_hosts = '["ojs.crossfieldjournal.org"]'
   trust_x_forwarded_for = On
   ```
   and restart:
   ```bash
   docker compose -f docker-compose.yml -f docker-compose.prod.yml restart app
   ```
5. In **Cloudflare Zero Trust → Networks → Tunnels**:
   - Create a tunnel, install `cloudflared` on the VM using the token command shown by Cloudflare.
   - Add public hostname: `ojs.crossfieldjournal.org` → `http://127.0.0.1:8080`.
6. Open `https://ojs.crossfieldjournal.org`, log in as `admin`, create the journal with path **`crossfield`**, and generate an **API Key** in your admin profile.

---

## 3. Backend (`my_Journal_BE`) on Render (or 2nd Oracle VM)
Set these environment variables:
- `NODE_ENV=production`
- `MONGO_URI=<MongoDB Atlas M0 URI>`
- `JWT_SECRET=<strong-random-secret>`
- `CLIENT_URL=https://crossfieldjournal.org`
- `FRONTEND_URL=https://crossfieldjournal.org`
- `OJS_URL=https://ojs.crossfieldjournal.org`
- `OJS_PUBLIC_URL=https://ojs.crossfieldjournal.org`
- `OJS_JOURNAL_PATH=crossfield`
- `OJS_API_KEY=<OJS admin API token>`
- `OJS_SYNC_SUBMISSIONS=false`
- `OJS_SYNC_INTERVAL_MS=60000`
- `OJS_WEBHOOK_SECRET=<strong-random-secret>`

Create your backend Sync Admin account and seed the initial issue once (required so `next build` on Cloudflare Pages has a current issue to render):
```bash
node seed.js
node create_editor.js "Crossfield Admin" editorial@crossfieldjournal.org <STRONG_PASSWORD> admin
```

---

## 4. Frontend (`my_Journal_FE`) on Cloudflare Pages
1. In **Cloudflare Dashboard → Workers & Pages → Create → Pages → Connect to Git**, pick `ROHINTH375/my_Journal_FE`.
2. Build settings:
   - **Build command:** `npm run build`
   - **Build output directory:** `out`
3. Environment variables (Production):
   - `NEXT_PUBLIC_SITE_URL=https://crossfieldjournal.org`
   - `NEXT_PUBLIC_API_URL=https://api.crossfieldjournal.org` *(or your Render URL)*
   - `NEXT_PUBLIC_OJS_URL=https://ojs.crossfieldjournal.org`
   - `NEXT_PUBLIC_OJS_JOURNAL_PATH=crossfield`
4. Attach custom domain **`crossfieldjournal.org`** (and `www.crossfieldjournal.org` redirecting to `crossfieldjournal.org`).
