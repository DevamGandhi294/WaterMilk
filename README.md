# Droply

Daily water and milk delivery: the vendor taps Done at each house, and the customer sees the monthly hisab.

| Folder | What it is |
| --- | --- |
| `server` | API and database (Node.js 22, PostgreSQL) |
| `apps/droply` | The app for customers, vendors and delivery people: website, and later Android (Flutter) |
| `packages/droply_core` | Code that customer and vendor pages share |

## Put it on the server

You need Docker and Nginx on the server, and a DNS A record for `droply.ecobridgers.com` that points to it.

First time:

```
git clone https://github.com/DevamGandhi294/WaterMilk.git droply && cd droply
cp .env.example .env
sed -i "s/^DB_PASSWORD=.*/DB_PASSWORD=$(openssl rand -hex 24)/; s/^TEST_OTP=.*/TEST_OTP=123456/" .env
P=$(for p in $(seq 8190 8299); do ss -ltn | grep -q ":$p " || { echo $p; break; }; done)   # a port no other project uses
sed -i "s/^WEB_PORT=.*/WEB_PORT=$P/" .env
docker compose up -d --build
sed "s/127.0.0.1:8090/127.0.0.1:$P/" deploy/nginx-site.conf | sudo tee /etc/nginx/conf.d/droply.conf
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d droply.ecobridgers.com
```

Check: `curl https://droply.ecobridgers.com/api/health`

Update to the newest version:

```
cd droply && git pull && docker compose up -d --build
```

Database copies are in `backups/`, one a day for 14 days. To put one back:

```
docker compose stop api
docker compose exec -T db pg_restore -U droply -d droply --clean --if-exists < backups/droply-2026-12-25.dump
docker compose start api
```

## Android app

Not used yet. To build a test APK, open **Actions**, **Test and build**, **Run workflow**. It goes to the [Test apps](https://github.com/DevamGandhi294/WaterMilk/releases/tag/test-apps) release. It is signed with a test key. For Google Play, build with `DROPLY_KEYSTORE`, `DROPLY_KEYSTORE_PASSWORD` and `DROPLY_KEY_ALIAS` set.

## Login codes

`TEST_OTP` in `.env` lets **every** number log in with that code. It is only for testing. Without it, codes are written to the server log until a WhatsApp provider is added in `server/src/messenger.ts`.

## Run the server on your computer

```
cd server
npm ci
DATABASE_URL=postgres://user:pass@localhost:5432/droply TEST_OTP=123456 npm start
```

## Tests

```
cd server && npm run check && TEST_DATABASE_URL=postgres://localhost/droply_test npm test   # wipes that database
cd packages/droply_core && flutter test
cd apps/droply && flutter test
```
