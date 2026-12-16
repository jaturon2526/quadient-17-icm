# Inspire Content Manager (ICM) 17

[![CI](https://github.com/jaturon2526/quadient-17-icm/actions/workflows/ci.yml/badge.svg)](https://github.com/jaturon2526/quadient-17-icm/actions/workflows/ci.yml)

Container ของ Quadient Inspire Content Manager 17.0 SP8 (UBI 10 minimal, non-root uid 1001) ที่เก็บข้อมูลใน PostgreSQL และรับ license จาก License Manager [`inspire-lm-0f73b823`](https://github.com/jaturon2526/quadient-17-lm-0f73b823)
CI ตรวจ `yamllint`, `docker compose config` และ `trivy` (config + secret) ทุก push

```text
 Designer / IPS ──30353──▶ inspire-icm ──quadientnet──▶ inspire-lm-0f73b823 (license 9961)
                               │
                               └──databasenet──▶ postgres-db:5432 (DB icm, ตาราง VCS)
```

## ⚠️ ข้อควรระวัง

- **`inspire-icm.env`** เก็บรหัส DB ห้ามนำขึ้น git และควรตั้ง `chmod 600` บน host ให้สร้างจาก `inspire-icm.env.example`
- **ต้องเริ่ม License Manager และ DB ก่อน ICM** และห้าม restart หรือแตะ container LM จากโปรเจ็คนี้
- **Container รันแบบ non-root (uid 1001, gid 0)** ห้ามใส่ `user: root` หรือ `privileged` กลับเข้าไป ถ้าเปลี่ยนจาก named volume เป็น bind mount ต้องให้ gid 0 เขียนได้
- **เปลี่ยนรหัส `admin` ของ ICM หลังติดตั้ง** เพราะ log จะเตือน `Insecure default password used for user admin` แล้วใช้รหัสเดียวกันเป็น `ICM_PASS` ของ IPS (ดู [เปลี่ยนรหัส admin](#เปลี่ยนรหัส-admin-หลังติดตั้ง))
- **Volume `quadient-data` ใช้ร่วมกับ `inspire-ips`** ห้ามใช้ `docker compose down -v` หรือ `docker volume prune` บน host ที่ใช้ร่วมกับ service อื่น
- **ไฟล์ `.sh`, `.yaml`, `.env` ต้องเป็น LF** (กำหนดไว้ใน `.gitattributes`)

## Build image

Image ไม่อยู่ใน registry ต้อง build เองจาก build kit ของ Quadient (`dockerfiles/` และ `content/` ที่มี `Inspire-Designer-Linux64-17.0-SP8.rpm`):

```bash
sed -i 's/\r$//' content/*.sh   # init script ต้องเป็น LF
docker build -t localhost/inspire/icm:latest --pull --target icm \
  --build-arg EULA_ACCEPTED=1 -f dockerfiles/Dockerfile content
```

> `EULA_ACCEPTED=1` = ยอมรับ EULA ของ Quadient

## ตั้งค่าและรัน

```bash
cp inspire-icm.env.example inspire-icm.env   # แล้วใส่ค่า (ไฟล์นี้ไม่อยู่ใน git)
chmod 600 inspire-icm.env
docker compose up -d
docker compose logs -f inspire-icm
```

| ตัวแปร | ความหมาย | ตัวอย่าง |
| --- | --- | --- |
| `CX_LICENSE` | `LS` = License Manager, `CL` = cloud key | `LS` |
| `CX_LIC_SERVER` | ชื่อ host ของ License Manager (หรือ activation key ถ้าเป็น `CL`) | `inspire-lm-0f73b823` |
| `DB_TYPE` | `PostgreSQL`, `MicrosoftSQL`, `MySQL`, `Oracle`, `SQLAzure` | `PostgreSQL` |
| `DB_HOST` / `DB_PORT` | DB server | `postgres-db` / `5432` |
| `DB_NAME` | ชื่อ database | `icm` |
| `DB_USER` / `DB_PASS` | user/รหัสของ DB | — |

| Host port | ใช้ทำอะไร |
| --- | --- |
| 30353 | ICM server (Inspire Designer, IPS) |

## Database

ICM สร้างตาราง `VCS` เองตอน start ครั้งแรก แต่ database และ user ต้องมีอยู่ก่อน

**DB สำหรับทดสอบ** สร้าง network `databasenet`, container `postgres-db` และ volume `icm-test-pgdata` โดยใช้ `DB_NAME`/`DB_USER`/`DB_PASS` จาก `inspire-icm.env`:

```bash
docker compose -p icm-test-db -f docker-compose.test-db.yaml --env-file inspire-icm.env up -d
```

**ใช้ DB ที่มีอยู่แล้ว** สร้าง network ครั้งเดียว (`docker network create databasenet`) แล้วนำ container DB เข้ามาใน network นี้ หรือชี้ `DB_HOST` ไปที่ server ภายนอก ถ้าจะสร้างตารางเอง:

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

ใน `docker compose logs inspire-icm` ต้องเห็น:

```text
Inspire Content Manager 17.0 SP8 Factory System
Net license (<IP ของ License Manager>)
Connected to database.
Started listening on port 30353
```

ฝั่ง License Manager ตรวจด้วย `./check-license.sh` ในโปรเจ็ค `quadient-17-lm-0f73b823`

## เปลี่ยนรหัส admin (หลังติดตั้ง)

ICM สร้าง user `admin` พร้อมรหัสค่าเริ่มต้นตอน start ครั้งแรกเสมอ ต้องเปลี่ยนรหัสผ่าน ICM Administrator เพราะตั้งจาก env หรือ command line ไม่ได้ (ดูหมายเหตุด้านล่าง)

1. เปิด Inspire Designer แล้วเข้า **ICM Administrator** (Windows)
2. Connect ไปที่ `<host>:30353` ด้วย user `admin` และรหัสค่าเริ่มต้น (ตามคู่มือ Quadient)
3. ไปที่ **Users → `admin` → Change Password** แล้วตั้งรหัสใหม่ตามนโยบายรหัสผ่านของ ICM
4. ตรวจผล:

   ```bash
   docker compose logs inspire-icm | grep SET_USER_PASSWORD   # ต้องเห็น ...;O;OK
   docker compose restart
   docker compose logs --since 1m inspire-icm | grep Insecure  # ต้องไม่มีผลลัพธ์
   ```

5. เก็บรหัสไว้ใน password manager และใส่เป็น `ICM_PASS` ใน `inspire-ips.env` ของโปรเจ็ค IPS

รหัสเก็บอยู่ใน DB จึงยังใช้ได้หลัง restart หรือ recreate container ตราบใดที่ไม่ลบ DB

> **หมายเหตุ:** อย่าใส่ `-insertadminname`/`-insertadminpassword` ใน `ADD_PARAMS` หรือ `SECURED_PARAMS` เพราะ option นี้เป็นคำสั่งที่รันครั้งเดียวแล้วจบ ICM จะเพิ่ม user แล้ว exit โดยไม่เปิด server และถ้ามี user นั้นอยู่แล้ว (รวมถึง `admin`) จะ exit 1 ทำให้ container restart วนซ้ำ (ทดสอบกับ 17.0 SP8)

## ดูแลระบบ

| งาน | คำสั่ง |
| --- | --- |
| หยุด / เริ่ม | `docker compose stop` / `docker compose start` |
| อัปเดตหลัง build image ใหม่ | `docker compose up -d --force-recreate` |
| ลบ container (เก็บข้อมูลไว้) | `docker compose down` |
| ลบ DB ทดสอบ (เก็บข้อมูลไว้) | `docker compose -p icm-test-db -f docker-compose.test-db.yaml down` |

## ไฟล์ในโปรเจ็ค

| ไฟล์ | หน้าที่ |
| --- | --- |
| `docker-compose.yaml` | service ICM |
| `docker-compose.test-db.yaml` | PostgreSQL สำหรับทดสอบ |
| `inspire-icm.env.example` | แม่แบบของ `inspire-icm.env` |
| `.github/workflows/ci.yml` | CI: yamllint, compose config, trivy |
