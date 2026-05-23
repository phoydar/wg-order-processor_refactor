import { TypeOrmModuleOptions } from '@nestjs/typeorm'
import { DataSourceOptions } from 'typeorm'
import { CreateOrderIntakeTables1779479000000 } from './migrations/1779479000000-CreateOrderIntakeTables'
import { ORDER_INTAKE_ENTITIES } from '../order-intake/infrastructure/persistence/typeorm/order-intake.entities'

export function shouldUseTypeOrmPersistence(): boolean {
  return process.env.ORDER_INTAKE_ATTEMPT_STORE === 'typeorm' || Boolean(process.env.DATABASE_URL)
}

export function getTypeOrmOptions(): TypeOrmModuleOptions {
  return getDataSourceOptions()
}

export function getDataSourceOptions(): DataSourceOptions {
  const ssl =
    process.env.DATABASE_SSL === 'true'
      ? {
          rejectUnauthorized: process.env.DATABASE_SSL_REJECT_UNAUTHORIZED !== 'false'
        }
      : undefined

  if (process.env.DATABASE_URL) {
    return {
      type: 'postgres',
      url: process.env.DATABASE_URL,
      ssl,
      entities: ORDER_INTAKE_ENTITIES,
      migrations: [CreateOrderIntakeTables1779479000000],
      synchronize: false
    }
  }

  return {
    type: 'postgres',
    host: process.env.POSTGRES_HOST ?? 'localhost',
    port: Number(process.env.POSTGRES_PORT ?? 5432),
    username: process.env.POSTGRES_USER ?? 'postgres',
    password: process.env.POSTGRES_PASSWORD ?? 'postgres',
    database: process.env.POSTGRES_DB ?? 'wg_order_processor',
    ssl,
    entities: ORDER_INTAKE_ENTITIES,
    migrations: [CreateOrderIntakeTables1779479000000],
    synchronize: false
  }
}
