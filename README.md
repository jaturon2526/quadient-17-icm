# Inspire Content Manager (ICM) 17

[![CI](https://github.com/jaturon2526/quadient-17-icm/actions/workflows/ci.yml/badge.svg)](https://github.com/jaturon2526/quadient-17-icm/actions/workflows/ci.yml)

Container ของ Quadient Inspire Content Manager 17.0 SP8 (UBI 10 minimal, non-root uid 1001) พร้อม PostgreSQL ใน compose เดียวกัน สร้าง user admin ของ ICM ให้อัตโนมัติตอน start ครั้งแรกจากค่าใน `.env` และรับ license จาก License Manager [`inspire-lm-0f73b823`](https://github.com/jaturon2526/quadient-17-lm-0f73b823)
CI ตรวจ `yamllint`, `shellcheck`, `docker compose config` และ `trivy` (config + secret) ทุก push

```text
 Designer / IPS ──30353──▶ inspire-icm ──quadientnet──▶ inspire-lm-0f73b823 (license 9961)
                               │
                               └──databasenet──▶ postgres-db:5432 (volume icm-pgdata, ตาราง VCS)

 docker compose up -d:  postgres-db (healthy) ─▶ icm-init (สร้าง ICM_USER แล้วจบ) ─▶ inspire-icm
```

## ⚠️ ข้อควรระวัง

- **`.env`** เก็บรหัส DB และรหัส ICM ห้ามนำขึ้น git และควรตั้ง `chmod 600` บน host ให้สร้างจาก `.env.example`
- **ต้องมี License Manager** ICM รอ LM ได้นานสุด 120 วินาทีตอน start (`-waitingtime 120`) ห้าม restart หรือแตะ container LM จากโปรเจ็คนี้
- **License อนุญาตให้รัน ICM ได้ครั้งละ 1 ตัว** ถ้ามี ICM ตัวที่สองต่อ LM เดียวกัน ตัวที่สองจะขึ้น `Number of licenses exceeded` แล้วปิดตัวเอง ต้องหยุดตัวหลักก่อนรันคำสั่งแบบครั้งเดียว (เช่น กู้รหัส admin)
- **Container รันแบบ non-root (uid 1001, gid 0)** ห้ามใส่ `user: root` หรือ `privileged` กลับเข้าไป ถ้าเปลี่ยนจาก named volume เป็น bind mount ต้องให้ gid 0 เขียนได้
- **ICM สร้าง `admin` / `pass` เองเสมอ** `icm-init` สร้าง admin คนใหม่ (`ICM_USER`) ให้ได้ แต่เปลี่ยนรหัส `admin` เดิมไม่ได้ ต้องปิดหรือเปลี่ยนรหัส `admin` ใน ICM Administrator หนึ่งครั้ง (ดู [user ของ ICM](#user-ของ-icm))
- **Volume `quadient-data` ใช้ร่วมกับ `inspire-ips`** ห้ามใช้ `docker compose down -v` หรือ `docker volume prune` บน host ที่ใช้ร่วมกับ service อื่น
- **ไฟล์ `.sh`, `.yaml`, `.env` ต้องเป็น LF** (กำหนดไว้ใน `.gitattributes`)

## Build image (tag ตามเวอร์ชัน Quadient)

Image ไม่อยู่ใน registry ต้อง build จากไฟล์ติดตั้งของ Quadient (`InstallerPackage-InspireDesigner-<version>-Linux64.zip` ซึ่งมีทั้ง `docker/` build kit และ rpm):

```bash
./build-image.sh InstallerPackage-InspireDesigner-17.0.723.0-SP9-Linux64.zip --accept-eula
# -> localhost/inspire/icm:17.0.723.0-SP9 (+ :latest)
```

- Tag มาจาก `LABEL com.quadient.version` และ `com.quadient.revision` ใน Dockerfile ของ Quadient ใน zip
- ใช้โฟลเดอร์ kit ที่แตกไว้แล้วแทน zip ก็ได้ (ต้องมี `dockerfiles/Dockerfile` และ `content/installer/*.rpm`)
- `--accept-eula` = ยอมรับ EULA ของ Quadient (`EULA.txt` ใน zip) ถ้าไม่ใส่ script จะไม่ build ให้
- `docker-compose.yaml` ใช้ `localhost/inspire/icm:${ICM_IMAGE_TAG:-17.0.723.0-SP9}` ถ้าจะใช้เวอร์ชันอื่นหรือย้อนกลับ ให้ตั้ง `ICM_IMAGE_TAG` ใน `.env` แล้ว `docker compose up -d`

> **อัปเกรดเวอร์ชัน:** ICM จะอัปเกรด storage ใน DB เมื่อ Designer เวอร์ชันใหม่ต่อเข้ามา หลังจากนั้นจะย้อนกลับไปใช้ ICM เวอร์ชันเก่าไม่ได้ (คู่มือหัวข้อ `-delayedstorageupgrade`) ต้อง dump DB ก่อนอัปเกรดเสมอ และ IPS กับ License Manager ควรเป็นเวอร์ชันที่ใช้ร่วมกันได้

ติดตั้งบน host ใหม่หรือย้ายเครื่อง: ดู [deployment-kit/DEPLOY.md](deployment-kit/DEPLOY.md)

## ตั้งค่าและรัน

```bash
cp .env.example .env   # แล้วใส่ค่า (ไฟล์นี้ไม่อยู่ใน git)
chmod 600 .env
docker compose up -d
docker compose logs -f inspire-icm
```

| ตัวแปร | ความหมาย | ตัวอย่าง |
| --- | --- | --- |
| `CX_LICENSE` | `LS` = License Manager, `CL` = cloud key | `LS` |
| `CX_LIC_SERVER` | ชื่อ host ของ License Manager (หรือ activation key ถ้าเป็น `CL`) | `inspire-lm-0f73b823` |
| `DB_NAME` | ชื่อ database (postgres-db สร้างให้ตอน start ครั้งแรก) | `icm` |
| `DB_USER` / `DB_PASS` | user/รหัสของ PostgreSQL | — |
| `ICM_USER` / `ICM_PASS` | admin ของ ICM ที่ `icm-init` สร้างตอน start ครั้งแรก ห้ามมีช่องว่าง ไม่ควรใช้ชื่อ `admin` และ IPS ใช้ค่าเดียวกัน | `icmadmin` |

`DB_TYPE=PostgreSQL`, `DB_HOST=postgres-db` และ `DB_PORT=5432` กำหนดไว้ใน `docker-compose.yaml` แล้ว ถ้ารหัสมีเครื่องหมาย `$` ให้ครอบค่าใน `.env` ด้วย `'...'`

| Host port | ใช้ทำอะไร |
| --- | --- |
| 30353 | ICM server (Inspire Designer, IPS) |
| 127.0.0.1:8091 | HTTP `/isalive` `/isready` `/metrics` (container 8080) ตั้ง `ICM_HTTP_BIND=0.0.0.0` / `ICM_HTTP_PORT` ใน `.env` ถ้าต้องให้ระบบ monitor ภายนอกเข้าถึง |

`ADD_PARAMS` ใน `docker-compose.yaml` ส่ง `-enablehttpconnections -waitingtime 120` ให้ ICM

## Database

Service `postgres-db` (postgres:16-alpine) อยู่ใน `docker-compose.yaml` เก็บข้อมูลใน volume `icm-pgdata` และเปิดให้เฉพาะ network `databasenet` (ไม่ publish port ออก host) ICM สร้างตาราง `VCS` เองตอน start ครั้งแรก

สำรองและกู้คืน:

```bash
set -a; . ./.env; set +a
mkdir -p backup && docker exec postgres-db pg_dump -U "$DB_USER" -d "$DB_NAME" | gzip > "backup/icm-$(date +%Y%m%d-%H%M%S).sql.gz"
# กู้คืน (ICM ต้องหยุดก่อน): docker compose stop inspire-icm
# zcat backup/<ไฟล์>.sql.gz | docker exec -i postgres-db psql -U "$DB_USER" -d "$DB_NAME"
```

ถ้าจะสร้างตารางเองบน DB อื่น:

```sql
-- PostgreSQL
CREATE TABLE VCS (Id VARCHAR(31) NOT NULL, Data BYTEA, PRIMARY KEY(Id));
-- Microsoft SQL Server
CREATE TABLE VCS (Id NVARCHAR(31) PRIMARY KEY, Data IMAGE);
```

Command line ที่ ICM สร้างจากตัวแปรข้างบน (สำหรับอ้างอิง):

```text
-p 30353 -connectstring "PostgreSQL:HOST=server;PORT=5432;DBNAME=database;USER=user;PASSWORD=***" -dbtype PostgreSQL -tablename VCS
-p 30353 -connectstring "DRIVER={ODBC Driver 17 for SQL Server};SERVER=server;UID=username;PWD=***" -dbtype MicrosoftSQL -tablename VCS
```

## เช็กว่า ICM ทำงานจริง

```bash
docker compose ps                                   # STATUS (healthy) = /isready ตอบ 200
curl -s http://127.0.0.1:8091/isready -o /dev/null -w '%{http_code}\n'   # 200
curl -s http://127.0.0.1:8091/metrics | grep ^icm_   # สำหรับ Prometheus
```

ใน `docker compose logs inspire-icm` ต้องเห็น:

```text
Inspire Content Manager 17.0 SP8 Factory System
Net license (<IP ของ License Manager>)
Connected to database.
HTTP Server started listening on port 8080
Started listening on port 30353
```

ฝั่ง License Manager ตรวจด้วย `./check-license.sh` ในโปรเจ็ค `quadient-17-lm-0f73b823`

## User ของ ICM

### สร้าง admin อัตโนมัติตอน start ครั้งแรก (`icm-init`)

`docker compose up -d` รัน service `icm-init` ([icm-init.sh](icm-init.sh)) ก่อน `inspire-icm` เสมอ โดย:

1. อ่าน `ICM_PASS` จาก compose secret (`/run/secrets/icm_pass`) รหัสจึงไม่อยู่ใน env ของ container
2. รัน ICM ด้วย `-insertadminname $ICM_USER -insertadminpassword ...` (ผ่าน `SECURED_PARAMS_FILE`) ICM สร้าง user แล้วปิดตัวเอง
3. ถือว่าสำเร็จทั้งกรณี `<user> inserted.` และ `User '<user>' already exists` จากนั้นเขียน marker `quadient-data:/icm/.icm-init-<DB_NAME>-<ICM_USER>` ครั้งต่อไปจะข้ามขั้นตอนนี้ จึงไม่มี ICM ตัวที่สองมาแย่ง license ตอน `up` ซ้ำ
4. ถ้าล้มเหลว เช่น รหัสไม่ผ่าน password policy `inspire-icm` จะไม่ start ดูสาเหตุได้ด้วย `docker compose logs icm-init`

ดูผล: `docker compose logs icm-init | grep icm-init` ต้องเห็น `icm-init: user '<ICM_USER>' created`

ถ้าต้องการรันใหม่ (เช่น เปลี่ยน `ICM_USER`) ให้ใช้ชื่อ user ใหม่ใน `.env` เพราะชื่อ marker อิงตาม user หรือลบ marker เดิมทิ้ง แล้ว `docker compose stop inspire-icm && docker compose up -d`

### ปิดหรือเปลี่ยนรหัส `admin` เดิม (ครั้งเดียวหลังติดตั้ง)

ICM สร้าง user `admin` พร้อมรหัสค่าเริ่มต้นตอน start ครั้งแรกเสมอ และ `-insertadminname` เปลี่ยนรหัส user ที่มีอยู่แล้วไม่ได้ ต้องทำผ่าน ICM Administrator:

1. เปิด Inspire Designer แล้วเข้า **ICM Administrator** (Windows)
2. Connect ไปที่ `<host>:30353` ด้วย `ICM_USER` / `ICM_PASS` (หรือ `admin` / `pass` ซึ่งเป็นค่าเริ่มต้นตามคู่มือ ICM หัวข้อ Server Administration)
3. ไปที่ **Users → `admin`** แล้ว **Change Password** (หรือปิดหรือลบ user ถ้าใช้ `ICM_USER` แทน)
4. ตรวจผล:

   ```bash
   docker compose logs inspire-icm | grep SET_USER_PASSWORD   # ต้องเห็น ...;O;OK
   docker compose restart
   docker compose logs --since 1m inspire-icm | grep Insecure  # ต้องไม่มีผลลัพธ์
   ```

5. ใส่ `ICM_USER` / `ICM_PASS` ชุดเดียวกันใน env ของโปรเจ็ค IPS

รหัสเก็บอยู่ใน DB จึงยังใช้ได้หลัง restart หรือ recreate container ตราบใดที่ไม่ลบ DB

### กู้รหัส admin (กรณีลืมรหัส)

คู่มือ ICM (§4.1 Command Line Parameters) ให้ใช้ `-insertadminname` สร้าง admin ชั่วคราว คำสั่งนี้เพิ่ม user แล้วปิดตัวเอง ใส่รหัสผ่านไฟล์ (`SECURED_PARAMS_FILE`) เพื่อไม่ให้รหัสโผล่ใน `ps` หรือ shell history:

```bash
F=$(mktemp) && chmod 644 "$F"          # uid 1001 ใน container ต้องอ่านได้
read -rs -p 'Temp admin password: ' P && printf -- '-insertadminname tempadmin -insertadminpassword %s\n' "$P" > "$F"; unset P
docker compose stop inspire-icm         # license รัน ICM ได้ครั้งละ 1 ตัว
docker compose run --rm -T --no-deps -v "$F:/run/recover:ro" \
  -e SECURED_PARAMS_FILE=/run/recover -e ADD_PARAMS= inspire-icm </dev/null   # ต้องเห็น "tempadmin inserted."
rm -f "$F"
docker compose start inspire-icm
```

จากนั้น login ด้วย `tempadmin` แล้วตั้งรหัสใหม่ให้ `admin` จากนั้น login เป็น `admin` แล้วลบ `tempadmin` ทิ้ง รหัสต้องผ่านนโยบายในแท็บ Password and Account Policy

> **หมายเหตุ:** อย่าใส่ `-insertadminname`/`-insertadminpassword` ใน `ADD_PARAMS` หรือ `SECURED_PARAMS` ของ `inspire-icm` (ให้ใช้ `icm-init` แทน) เพราะ option นี้เป็นคำสั่งที่รันครั้งเดียวแล้วจบ ICM จะเพิ่ม user แล้ว exit โดยไม่เปิด server และถ้ามี user นั้นอยู่แล้ว (รวมถึง `admin`) จะ exit 1 ทำให้ container restart วนซ้ำ (ทดสอบกับ 17.0 SP8)

## ดูแลระบบ

| งาน | คำสั่ง |
| --- | --- |
| หยุด / เริ่ม | `docker compose stop` / `docker compose start` |
| อัปเดตหลัง build image ใหม่ | `docker compose up -d --force-recreate` |
| ลบ container (เก็บข้อมูลไว้) | `docker compose down` |
| ดู log ของ init | `docker compose logs icm-init` |

## ไฟล์ในโปรเจ็ค

| ไฟล์ | หน้าที่ |
| --- | --- |
| `docker-compose.yaml` | `postgres-db`, `icm-init`, `inspire-icm` (+ healthcheck `/isready`) |
| `icm-init.sh` | สร้าง admin ของ ICM ตอน start ครั้งแรก (one-shot, idempotent) |
| `build-image.sh` | build image จาก zip ของ Quadient แล้ว tag ตามเวอร์ชัน |
| `deployment-kit/` | `make-kit.sh` (สร้าง kit), `install.sh` (preflight + ติดตั้ง/อัปเกรด), `DEPLOY.md` |
| `.env.example` | แม่แบบของ `.env` |
| `.github/workflows/ci.yml` | CI: yamllint, shellcheck, compose config, trivy |
