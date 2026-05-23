# WG Order Processor Refactor

Clean-slate rebuild workspace for the Wallace Graphics order processor.

## Requirements

- Node.js 18+
- npm 10+
- Docker Desktop, when using local PostgreSQL

## Setup

```bash
npm install
cp .env.example .env
```

For quick API development without a database, leave:

```bash
ORDER_INTAKE_ATTEMPT_STORE=memory
```

For local PostgreSQL-backed intake attempts, start the database, run migrations,
and switch persistence to TypeORM:

```bash
npm run db:up
npm run db:migrate:api
```

Then set this in `.env`:

```bash
ORDER_INTAKE_ATTEMPT_STORE=typeorm
```

Start the API:

```bash
npm run dev
```

The API defaults to `http://localhost:3000`.

## Local PostgreSQL

The local database uses Docker Compose and the official `postgres:16-alpine`
image. It stores data in the named Docker volume
`wg-order-processor_refactor_wg_order_processor_postgres_data`.

Common commands:

```bash
npm run db:up       # start local Postgres
npm run db:status   # show Compose service status
npm run db:logs     # follow Postgres logs
npm run db:down     # stop Postgres, keep volume/data
```

To delete local database data, remove the named Docker volume manually from
Docker Desktop or run:

```bash
docker compose down --volumes
```

## Object Storage

Order intake reads copied CSV files through `ObjectStoragePort`.

For quick local development and tests, keep:

```bash
OBJECT_STORAGE_ADAPTER=fixture
```

For production-shaped S3 reads, set:

```bash
OBJECT_STORAGE_ADAPTER=s3
AWS_REGION=us-east-1
```

The S3 adapter reads the object identified by `copy.bucket` and `copy.key` in
the Lambda metadata payload. AWS credentials are resolved by the AWS SDK default
provider chain, so local development can use `AWS_PROFILE` and deployed
environments can use the runtime role.

For LocalStack or MinIO-style development, configure:

```bash
AWS_S3_ENDPOINT=http://localhost:4566
AWS_S3_FORCE_PATH_STYLE=true
```

## Verification

```bash
npm run build:api
npm run test:api
npm run lint:api
```
