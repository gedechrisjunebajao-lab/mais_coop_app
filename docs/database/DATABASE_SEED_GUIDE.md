# MAIS Coop development database seed guide

## Seed script

The package script `npm run seed` runs
[`seed.js`](../../backend/src/modules/database/seed.js) from the `backend`
directory. It connects through `MONGO_URI` and uses Mongoose upserts to create
or update fixture records.

The script provisions:

- Five employee test users and ten member test users.
- Five configured loan products.
- Member account snapshots and posted share-capital contribution transactions.
- Two appointment fixtures and three loan fixtures.
- Audit entries for seeded members.

The script does not clear collections. Some records are upserted, while
contribution transactions are created only if their reference does not
already exist. Existing products or unrelated records are not deleted. The
script does not seed repayment schedules or a consistent release transaction
history; account balances, loan values, and transaction history should not be
treated as a reconciled ledger.

## Safety warning

**Use only an isolated local/development database. Never point this script at
production, staging data used by real users, or a shared database.**

Current code limitations that matter before running it:

- It has no production-environment refusal or database-name allowlist.
- If `SEED_PASSWORD` is unset, it uses an embedded development password.
  Setting `SEED_PASSWORD` overrides it, but assigns the same password to all
  seed users. Use a throwaway local-only value, then remove it.
- It attempts to drop the legacy `externalId_1` index from `users` if present.
- It overwrites fixture users/accounts and several fixture records on rerun.

These are properties of the current script, not a recommendation to rely on
the embedded password or to run the seed against any shared environment.

## Controlled development loan reset

The loan reset is a separate, manually invoked operation; it is not part of
server startup or `npm run seed`. By default, it runs read-only:

```powershell
Set-Location C:\path\to\mais_coop_app\backend
npm run reset:development-loans -- --dry-run
```

Only run the reset after confirming the intended local database and stopping
all normal and staging application writers. The reset script is restricted to
`mongodb://127.0.0.1:27017/mais_coop_app` with `NODE_ENV=development`, checks
the audited collection counts and loan relationships, and aborts on unexpected
or partial target state. Execution requires an explicit confirmation token and
writer-pause acknowledgement:

```powershell
npm run reset:development-loans -- --execute `
  --confirm-loan-reset=DELETE_LOANPRODUCTS_AND_LOANS --writers-paused
```

Execution creates a complete database archive under
`%LOCALAPPDATA%\mais-coop-reset-backups`, verifies it with
`mongorestore --dryRun`, then rechecks collection contents and indexes before
deleting documents only from `loans` and `loanproducts`. MongoDB Database Tools
must be installed; set `MONGODB_TOOLS_BIN` if they are not in the script's
default local install path. The script does not drop collections or indexes,
modify other collections, or seed replacement loan data. Re-running after a
successful reset reports the empty-target state without deleting anything.

## Safe local procedure

1. Start a local MongoDB instance and create a disposable development database.
2. In `backend/.env` (not committed), set `MONGO_URI` to that local database,
   set `NODE_ENV=development`, and set a private `SEED_PASSWORD` for local
   fixtures. Do not copy production credentials or data.
3. Before execution, verify the `MONGO_URI` target and database name locally.
   The seed has no built-in confirmation prompt or target guard.
4. Run from the backend directory:

   ```powershell
   Set-Location C:\path\to\mais_coop_app\backend
   npm run seed
   ```

5. Confirm the completion message and inspect only the intended local
   collections. Remove `SEED_PASSWORD` from the process/environment when
   finished; keep `.env` out of version control.

## Environment variables

| Variable | Use |
| --- | --- |
| `MONGO_URI` | Required connection target; choose an isolated local database |
| `SEED_PASSWORD` | Overrides the script's embedded fallback; shared by fixture accounts |
| `NODE_ENV` | Does not currently prevent production execution; set to `development` but still verify the URI |

The example Mongo URI in `backend/.env.example` uses the database name
`mais_coop_app`; your actual environment may override it.

## Fixture interpretation

Seed product rates, amounts, eligibility strings, account balances, and
statuses are test fixtures. They are not confirmed cooperative policy or
financial records. Repeated seeding updates account aggregate balances
directly without deriving them from all transactions. The seed's fixture loan
records do not create schedules, and the code does not perform a full
reconciliation afterward.

The current inspected database had more loan products and audit entries than
the seed creates, which is expected when a database has been used or contains
records from other sources. Counts in
[DATABASE_SCHEMA.md](./DATABASE_SCHEMA.md) are an inspection snapshot, not a
target count for the seed script.

## Tests

Run backend tests separately from seeding:

```powershell
Set-Location C:\path\to\mais_coop_app\backend
npm test
```

The test command does not run the seed script.
