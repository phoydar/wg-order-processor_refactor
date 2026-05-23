import { MigrationInterface, QueryRunner } from 'typeorm'

export class CreateOrderIntakeTables1779479000000 implements MigrationInterface {
  name = 'CreateOrderIntakeTables1779479000000'

  async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE "order_intake_sources" (
        "id" varchar(80) PRIMARY KEY,
        "identity_key" varchar(1024) NOT NULL UNIQUE,
        "source_bucket" varchar(255) NOT NULL,
        "source_key" varchar(1024) NOT NULL,
        "source_etag" varchar(255) NOT NULL,
        "source_size" integer,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now()
      )
    `)

    await queryRunner.query(`
      CREATE TABLE "order_intake_runs" (
        "id" varchar(80) PRIMARY KEY,
        "source_id" varchar(80) NOT NULL,
        "attempt_number" integer NOT NULL,
        "status" varchar(40) NOT NULL,
        "copy_bucket" varchar(255) NOT NULL,
        "copy_key" varchar(1024) NOT NULL,
        "file_name" varchar(512) NOT NULL,
        "content_type" varchar(120),
        "content_length" integer,
        "received_at" timestamptz NOT NULL,
        "event_name" varchar(120),
        "event_time" timestamptz,
        "event_region" varchar(80),
        "event_sequencer" varchar(255),
        "failure_reason" text,
        "created_at" timestamptz NOT NULL DEFAULT now(),
        "updated_at" timestamptz NOT NULL DEFAULT now(),
        CONSTRAINT "FK_order_intake_runs_source"
          FOREIGN KEY ("source_id") REFERENCES "order_intake_sources"("id") ON DELETE CASCADE,
        CONSTRAINT "UQ_order_intake_runs_source_attempt"
          UNIQUE ("source_id", "attempt_number")
      )
    `)

    await queryRunner.query(`
      CREATE INDEX "IDX_order_intake_runs_source_status"
        ON "order_intake_runs" ("source_id", "status")
    `)

    await queryRunner.query(`
      CREATE TABLE "order_intake_status_transitions" (
        "id" varchar(80) PRIMARY KEY,
        "run_id" varchar(80) NOT NULL,
        "from_status" varchar(40),
        "to_status" varchar(40) NOT NULL,
        "reason" text,
        "created_at" timestamptz NOT NULL,
        CONSTRAINT "FK_order_intake_status_transitions_run"
          FOREIGN KEY ("run_id") REFERENCES "order_intake_runs"("id") ON DELETE CASCADE
      )
    `)

    await queryRunner.query(`
      CREATE INDEX "IDX_order_intake_status_transitions_run_created"
        ON "order_intake_status_transitions" ("run_id", "created_at")
    `)

    await queryRunner.query(`
      CREATE TABLE "order_intake_validation_errors" (
        "id" varchar(80) PRIMARY KEY,
        "run_id" varchar(80) NOT NULL,
        "row" integer NOT NULL,
        "column" varchar(255) NOT NULL,
        "code" varchar(120) NOT NULL,
        "message" text NOT NULL,
        CONSTRAINT "FK_order_intake_validation_errors_run"
          FOREIGN KEY ("run_id") REFERENCES "order_intake_runs"("id") ON DELETE CASCADE
      )
    `)

    await queryRunner.query(`
      CREATE INDEX "IDX_order_intake_validation_errors_run"
        ON "order_intake_validation_errors" ("run_id")
    `)
  }

  async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query('DROP TABLE "order_intake_validation_errors"')
    await queryRunner.query('DROP TABLE "order_intake_status_transitions"')
    await queryRunner.query('DROP TABLE "order_intake_runs"')
    await queryRunner.query('DROP TABLE "order_intake_sources"')
  }
}
