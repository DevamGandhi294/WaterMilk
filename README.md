# Novito

Daily water and milk delivery: the vendor taps Done at each house, and the customer sees the monthly hisab.

| Folder | What it is |
| --- | --- |
| `server` | API and database (Node.js 22, PostgreSQL) |
| `apps/customer` | Customer app for Android and the customer website (Flutter) |
| `apps/vendor` | Vendor app for Android (Flutter) |
| `packages/novito_core` | Code both apps share |

## Put it on the server

You need Docker and Nginx on the server, and a DNS A record for `droply.ecobridgers.com` that points to it.

First time:

```
git clone https://github.com/DevamGandhi294/WaterMilk.git novito && cd novito
cp .env.example .env
sed -i "s/^DB_PASSWORD=.*/DB_PASSWORD=$(openssl rand -hex 24)/; s/^TEST_OTP=.*/TEST_OTP=$(shuf -i 1000-9999 -n 1)/" .env
docker compose up -d --build
sudo cp deploy/nginx-site.conf /etc/nginx/sites-available/novito
sudo ln -s /etc/nginx/sites-available/novito /etc/nginx/sites-enabled/novito
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d droply.ecobridgers.com
```

Check: `curl https://droply.ecobridgers.com/api/health`

Update to the newest version:

```
cd novito && git pull && docker compose up -d --build
```

Database copies are in `backups/`, one a day for 14 days. To put one back:

```
docker compose stop api
docker compose exec -T db pg_restore -U novito -d novito --clean --if-exists < backups/novito-2026-12-25.dump
docker compose start api
```

## Android apps

Every push to `main` builds both APK files and puts them in the [Test apps](https://github.com/DevamGandhi294/WaterMilk/releases/tag/test-apps) release. They are signed with a test key. For Google Play, build with `NOVITO_KEYSTORE`, `NOVITO_KEYSTORE_PASSWORD` and `NOVITO_KEY_ALIAS` set.

## Login codes

`TEST_OTP` in `.env` lets **every** number log in with that code. It is only for testing. Without it, codes are written to the server log until a WhatsApp provider is added in `server/src/messenger.ts`.

## Run the server on your computer

```
cd server
npm ci
DATABASE_URL=postgres://user:pass@localhost:5432/novito TEST_OTP=1234 npm start
```

## Tests

```
cd server && npm run check && TEST_DATABASE_URL=postgres://localhost/novito_test npm test   # wipes that database
cd packages/novito_core && flutter test
cd apps/customer && flutter test
cd apps/vendor && flutter test
```
