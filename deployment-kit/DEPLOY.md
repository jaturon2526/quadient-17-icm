# Deployment kit: Inspire Content Manager (ICM) 17

ใช้ชุดนี้เมื่อต้องติดตั้ง ICM (PostgreSQL + `icm-init` + ICM) บน docker host ใหม่ หรือย้ายไปเครื่องอื่น

## ⚠️ อ่านก่อน

- **License อนุญาตให้รัน ICM ได้ครั้งละ 1 ตัว** ตอนย้าย host ให้หยุดเครื่องเก่าก่อน (`docker compose stop inspire-icm`) แล้วค่อยเริ่มเครื่องใหม่
- **Image ของ ICM ไม่มีใน registry** ต้อง build จาก build kit ของ Quadient (`./build-image.sh`) หรือใส่ไว้ใน kit ด้วย `--with-image` ถ้าแจกจ่าย image ต้องอยู่ภายใต้ license ของ Quadient เท่านั้น
- **`db-dump.sql.gz` (`--with-db-dump`) คือข้อมูลทั้งหมดของ ICM** ต้องเก็บและส่งต่อแบบ private
- Kit จะไม่มี `.env` ติดไปด้วย เพราะ `.env` มีรหัส

## ความต้องการของ host

- Linux x86_64, Docker Engine และ docker compose v2 (user อยู่ในกลุ่ม `docker`)
- License Manager (`quadient-17-lm-0f73b823`) รันอยู่บน host เดียวกัน (มี network `quadientnet`)
- พอร์ต 30353 และ 8091 (หรือ `ICM_HTTP_PORT`) ต้องว่าง
- ถ้าจะ build image บนเครื่องนั้น ต้องมี build kit ของ Quadient และต่ออินเทอร์เน็ตได้ (ใช้ดึง base image UBI และ ODBC driver)

## Build image (เวอร์ชันตาม build kit ของ Quadient)

```bash
./build-image.sh /path/to/quadient-docker-kit --accept-eula
# -> localhost/inspire/icm:17.0.709.0-SP8 (+ :latest)
```

Tag มาจาก `LABEL com.quadient.version` และ `com.quadient.revision` ใน `dockerfiles/Dockerfile` ของ kit
`docker-compose.yaml` ใช้ tag นี้เป็นค่าเริ่มต้น ถ้าเป็นเวอร์ชันอื่นให้ตั้ง `ICM_IMAGE_TAG=<tag>` ใน `.env`

## สร้าง kit (บนเครื่องที่มี repo หรือบน host เดิม)

```bash
set -a; . ./.env; set +a
mkdir -p backup && docker exec postgres-db pg_dump -U "$DB_USER" -d "$DB_NAME" | gzip > backup/icm-move.sql.gz   # ถ้าจะย้ายข้อมูล
./deployment-kit/make-kit.sh --with-image --with-db-dump backup/icm-move.sql.gz
# -> dist/inspire-icm-kit-<tag>-*.tar.gz + .sha256
```

- `--with-image`: ใส่ image ของ ICM และ PostgreSQL มาด้วย ทำให้ host ใหม่ไม่ต้อง build และไม่ต้องต่ออินเทอร์เน็ต
- `--with-db-dump FILE`: ใส่ข้อมูล ICM มาด้วย `install.sh` จะ restore ให้เฉพาะกรณีที่ DB ยังว่าง (ยังไม่มีตาราง `vcs`)

## ติดตั้งบน host ใหม่ (Linux)

```bash
scp dist/inspire-icm-kit-*.tar.gz* user@newhost:~
ssh user@newhost
sha256sum -c inspire-icm-kit-*.tar.gz.sha256
tar xzf inspire-icm-kit-*.tar.gz
mv inspire-icm-kit-*/ quadient-17-icm && cd quadient-17-icm

./install.sh --check      # preflight อย่างเดียว ไม่แก้อะไร
./install.sh              # รอบแรกจะสร้าง .env (chmod 600) แล้วหยุด
vi .env                   # ใส่ CX_LIC_SERVER, DB_NAME/USER/PASS, ICM_USER/ICM_PASS
./install.sh              # load image -> restore dump (ถ้า DB ว่าง) -> start -> รอ healthy -> ตรวจ /isready
```

`install.sh` รันซ้ำได้ ถ้า ICM รันอยู่แล้วจะ dump DB ลง `backup/` ก่อน แล้วจึง recreate
Compose ใช้ชื่อ project `quadient-17-icm` คงที่ ชื่อโฟลเดอร์จึงไม่มีผล

## หลังติดตั้ง

- ปิดหรือเปลี่ยนรหัส `admin` (ค่าเริ่มต้น `pass`) ใน ICM Administrator (README หัวข้อ "User ของ ICM")
- ตั้ง `ICM_USER` / `ICM_PASS` ชุดเดียวกันใน IPS แล้ว restart IPS
- เมื่อเครื่องใหม่ผ่านแล้ว ให้ปิด ICM เครื่องเก่าถาวร (`docker compose down`) แต่เก็บ volume `icm-pgdata` ไว้เป็น backup

## Rollback

หยุดเครื่องใหม่ (`docker compose stop inspire-icm`) แล้วเปิดเครื่องเก่ากลับ (`docker compose start inspire-icm`)
ถ้าเป็นการอัปเกรด image ให้ตั้ง `ICM_IMAGE_TAG` กลับเป็น tag เดิมใน `.env` แล้ว `docker compose up -d`
ถ้า DB เสีย ให้ restore จาก `backup/` (README หัวข้อ Database)
