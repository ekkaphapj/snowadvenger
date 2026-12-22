# Antarctic Snow Cruiser — Cloudflare Workers + D1 Co-op Server

เซิร์ฟเวอร์สำหรับโหมดเล่นหลายคน (Co-op Expedition) ใช้ **Cloudflare Workers + Cloudflare D1 (SQLite)** ฟรีและรองรับทั้งเวอร์ชันเว็บ (`https://ekkaphapj.github.io/snowadvenger/`) และเวอร์ชัน PC

## วิธี Deploy ขึ้น Cloudflare (ใช้เวลา ~2 นาที)
1. ดับเบิลคลิก [deploy_cloudflare.bat](./deploy_cloudflare.bat) (หรือรันคำสั่งด้านล่างทีละบรรทัด):
   ```bash
   npx wrangler login
   npx wrangler d1 create snow_cruiser_coop
   ```
2. นำค่า `database_id` ที่ได้ไปใส่แทน `REPLACE_WITH_YOUR_D1_DATABASE_ID` ใน [wrangler.toml](./wrangler.toml)
3. สร้างตารางใน D1 และ Deploy Worker:
   ```bash
   npx wrangler d1 execute snow_cruiser_coop --remote --file=./schema.sql
   npx wrangler deploy
   ```
4. นำลิงก์ `https://snow-cruiser-coop-d1.<subdomain>.workers.dev` ที่ได้ ไปวางในเมนู **เล่นหลายคน (Co-op)** ภายในเกม (เกมจะบันทึก URL ให้อัตโนมัติ) แล้วกด **สร้างห้อง** เพื่อแชร์รหัส 4 ตัวให้เพื่อนเข้าร่วมได้เลย!

## การเล่นร่วมกัน (Co-op Roles)
- **ผลัดกันขับรถ:** เดินขึ้นชั้น 2 ไปที่เบาะคนขับ กด `[E]` เพื่อควบคุมรถ เมื่อเหนื่อยหรือต้องพักให้จอดรถแล้วกด `[E]` ลุกจากเบาะเพื่อให้เพื่อนขึ้นขับแทน
- **ซ่อมรถระหว่างเดินทาง:** เพื่อนเดินลงชั้น 1 เข้าห้องเครื่องยนต์ กด `[E]` ซ่อมเครื่องยนต์/ตัวถัง/ยาง หรือเปลี่ยนยางอะไหล่ท้ายรถขณะที่คนขับยังขับอยู่ได้ทันที
- **ทำอาหาร & นอนพักฟื้นแรง:** เพื่อนสามารถทำอาหารในห้องครัวชั้น 1 หรือพักงีบในห้องนอนชั้น 2 เพื่อฟื้นพลังงานโดยไม่ขัดจังหวะคนขับ
