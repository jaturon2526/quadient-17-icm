# CLAUDE.md

## รูปแบบการตอบ

- ตอบกระชับ 1-3 บรรทัด เป็นภาษาไทย (ยกเว้นผู้ใช้ขอรายละเอียดเพิ่ม)
- คำสั่ง, syntax, ชื่อไฟล์, config และโค้ด ใช้ภาษาอังกฤษตามต้นฉบับ ไม่แปล
- ถ้าคำสั่งต่างกันตาม OS ให้ระบุว่าเป็นของ Windows (PowerShell) / Linux / macOS

## ขอบเขตความสามารถที่ใช้ในโปรเจ็คนี้

- **OS commands**: Windows (PowerShell), Linux (bash), macOS (zsh/bash); line endings (CRLF/LF)
- **Docker / Podman**: `docker load/tag/save`, `podman`, systemd unit (เลิกใช้แล้ว)
- **Docker Compose**: `docker compose` / `podman-compose`, ports, volumes, networks, env_file
- **Inspire Content Manager (ICM)**: startup parameters, DB backend (PostgreSQL / Microsoft SQL), HTTP monitoring (`/isalive`, `/isready`, `/metrics`) — ใช้ skill `icm-server-administration`
- **SSH**: remote host, `scp`/`rsync`
- **CVE / security scan**: `trivy`, `grype`, `docker scout` สำหรับ image และ compose config

## บริบทโปรเจ็ค

- Container `inspire-icm` รัน Quadient Inspire Content Manager จาก image `localhost/inspire/icm:<version>-<revision>` (compose default `${ICM_IMAGE_TAG:-17.0.723.0-SP9}`)
- Build: `./build-image.sh <InstallerPackage-InspireDesigner-*-Linux64.zip | kit dir> --accept-eula` — tag จาก `LABEL com.quadient.version/revision` ใน Dockerfile ของ Quadient; zip ล่าสุด `G:\docker-dev\InstallerPackage-InspireDesigner-17.0.723.0-SP9-Linux64.zip` (บน host: `~/quadient-icm-build/`)
- Deployment kit: `deployment-kit/make-kit.sh [--with-image] [--with-db-dump F]` → `dist/*.tar.gz`; บน host ใหม่ `./install.sh --check` แล้ว `./install.sh`; compose ใช้ `name: quadient-17-icm` คงที่
- HTTP monitoring: `ADD_PARAMS=-enablehttpconnections -waitingtime 120` (ใน compose), host `127.0.0.1:8091` → 8080, healthcheck `curl /isready`
- Port `30353` (ICM server) — client เช่น Inspire Designer และ `quadient-17-ips` (`ICM_HOST=inspire-icm`, `ICM_PORT=30353`) เชื่อมเข้ามา
- License: ใช้ License Manager container `inspire-lm-0f73b823` (โปรเจ็ค `../quadient-17-lm-0f73b823`) ผ่าน network `quadientnet` (`CX_LIC_SERVER`)
- คู่มือ Quadient 17.0 (PDF + HTML help ที่ grep ได้): `G:\Documents\Inspire Designer 17.0` (`help\InspireContentManager\en\ICMServerCommands.html`)
- Compose เดียว: `postgres-db` (postgres:16-alpine, volume `icm-pgdata`, network `databasenet` ซึ่ง IPS ใช้แบบ external) → `icm-init` (one-shot) → `inspire-icm`; DB_TYPE/HOST/PORT fix ใน compose, `.env` ใส่แค่ CX_*, DB_NAME/USER/PASS, ICM_USER/ICM_PASS
- `icm-init.sh`: สร้าง admin `ICM_USER` ด้วย `-insertadminname` (รหัสจาก compose secret `icm_pass` ← `ICM_PASS`), นับ `already exists` เป็นสำเร็จ, เขียน marker `quadient-data:/icm/.icm-init-<DB_NAME>-<ICM_USER>` ให้ `up` ครั้งต่อไปข้าม (กัน ICM ตัวที่สองแย่ง license); `admin`/`pass` เดิมยังต้องปิด/เปลี่ยนใน ICM Administrator
- Volume `quadient-data` (`/opt/Quadient/Inspire-Designer-data`) ใช้ร่วมกับ `inspire-ips`
- Deploy: `docker compose up -d` (systemd unit เดิมเลิกใช้แล้ว)
- ตรวจสถานะ: log ต้องมี `Net license (<IP ของ LM>)`, `Connected to database.`, `Started listening on port 30353`; ฝั่ง LM ใช้ `../quadient-17-lm-0f73b823/check-license.sh`

## ข้อควรระวัง

- `.env` มี license key, `DB_PASS` และ `ICM_PASS` — git-ignored ห้ามแสดงค่า, ใช้ `.env.example` เป็นแม่แบบ
- ต้องเริ่ม `inspire-lm-0f73b823` และ DB ก่อน ICM; ห้ามแตะ/restart container LM จากโปรเจ็คนี้
- License รัน ICM ได้ครั้งละ 1 ตัว (ตัวที่สอง: `Number of licenses exceeded` → shutdown) — ต้อง `docker compose stop` ก่อน `docker compose run` แบบ one-shot (เช่น กู้รหัสด้วย `-insertadminname`); `docker compose run` ผ่าน ssh ต้องใส่ `-T </dev/null` ไม่งั้นกิน stdin
- Image รันเป็น non-root uid 1001 / gid 0 อยู่แล้ว — ห้ามใส่ `user: root` หรือ `privileged` กลับมา; ถ้าใช้ bind mount แทน volume ต้องให้ gid 0 เขียนได้
- หลังติดตั้งต้องปิด/เปลี่ยนรหัส `admin` ผ่าน ICM Administrator (ขั้นตอนใน README); IPS ใช้ `ICM_USER`/`ICM_PASS` ชุดเดียวกัน — ห้ามใช้ `-insertadminname`/`-insertadminpassword` ใน `ADD_PARAMS`/`SECURED_PARAMS` ของ `inspire-icm` (ใช้ `icm-init`) (เป็น one-shot: insert แล้ว exit, ถ้ามี user แล้ว exit 1 → restart loop)
- ไฟล์ `.sh`, `.yaml`, `.env` ต้องเป็น LF (บังคับด้วย `.gitattributes`)
- Deploy ทดสอบ: host/user/path อยู่ใน `CLAUDE.local.md` (git-ignored) — host ใช้ร่วมกับ service อื่น (LM, sonarqube, pdf-editor); ห้ามใช้ `docker compose down -v` หรือ prune
- CI: `.github/workflows/ci.yml` (yamllint, shellcheck scripts, `docker compose config`, trivy config/secret scan) ต้องผ่านก่อน merge
