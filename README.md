# Novito

Daily water and milk delivery: the vendor taps Done at each house, and the customer sees the monthly hisab.

| Folder | What it is |
| --- | --- |
| `server` | API and database (Node.js 22, PostgreSQL) |
| `apps/customer` | Customer app for Android and the customer website (Flutter) |
| `apps/vendor` | Vendor app for Android (Flutter) |
| `packages/novito_core` | Code both apps share |

## Run the server on your computer

```
cd server
npm ci
DATABASE_URL=postgres://user:pass@localhost:5432/novito TEST_OTP=1234 npm start
```

`TEST_OTP` lets every number log in with that code. Never set it on a server with real customers.

## Tests

```
cd server && npm run check && TEST_DATABASE_URL=postgres://localhost/novito_test npm test   # wipes that database
cd packages/novito_core && flutter test
cd apps/customer && flutter test
cd apps/vendor && flutter test
```
