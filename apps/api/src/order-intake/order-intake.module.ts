import { Module } from '@nestjs/common'
import { TypeOrmModule } from '@nestjs/typeorm'
import { shouldUseTypeOrmPersistence } from '../database/typeorm-options'
import { shouldUseS3ObjectStorage } from '../shared/config/object-storage-options'
import { CLOCK_PORT } from '../shared/ports/clock.port'
import { ID_GENERATOR_PORT } from '../shared/ports/id-generator.port'
import { OBJECT_STORAGE_PORT } from '../shared/ports/object-storage.port'
import { CryptoIdGeneratorAdapter } from '../shared/adapters/crypto-id-generator.adapter'
import { SystemClockAdapter } from '../shared/adapters/system-clock.adapter'
import { ORDER_INTAKE_ATTEMPT_STORE } from './application/ports/order-intake-attempt-store.port'
import { ORDER_INTAKE_QUEUE } from './application/ports/order-intake-queue.port'
import { ORDER_REFERENCE_DATA_PORT } from './application/ports/order-reference-data.port'
import { OrderCsvValidatorService } from './application/services/order-csv-validator.service'
import { GetOrderIntakeRunUseCase } from './application/use-cases/get-order-intake-run.use-case'
import { ProcessOrderIntakeRunUseCase } from './application/use-cases/process-order-intake-run.use-case'
import { RecordS3IntakeUseCase } from './application/use-cases/record-s3-intake.use-case'
import { ReplayOrderIntakeRunUseCase } from './application/use-cases/replay-order-intake-run.use-case'
import { FixtureObjectStorageAdapter } from './infrastructure/object-storage/fixture-object-storage.adapter'
import { S3ObjectStorageAdapter } from './infrastructure/object-storage/s3-object-storage.adapter'
import { InMemoryOrderIntakeAttemptStoreAdapter } from './infrastructure/persistence/in-memory-order-intake-attempt-store.adapter'
import { ORDER_INTAKE_ENTITIES } from './infrastructure/persistence/typeorm/order-intake.entities'
import { TypeOrmOrderIntakeAttemptStoreAdapter } from './infrastructure/persistence/typeorm/typeorm-order-intake-attempt-store.adapter'
import { InMemoryOrderIntakeQueueAdapter } from './infrastructure/queues/in-memory-order-intake-queue.adapter'
import { FixtureOrderReferenceDataAdapter } from './infrastructure/reference-data/fixture-order-reference-data.adapter'
import { OrderIntakeWorker } from './infrastructure/workers/order-intake-worker'
import { OrderIntakeController } from './infrastructure/http/v1/order-intake.controller'
import { OrderIntakeSignatureGuard } from './infrastructure/http/v1/guards/order-intake-signature.guard'
import { OperatorRoleGuard } from './infrastructure/http/v1/guards/operator-role.guard'

const useTypeOrmPersistence = shouldUseTypeOrmPersistence()
const useS3ObjectStorage = shouldUseS3ObjectStorage()

@Module({
  imports: useTypeOrmPersistence ? [TypeOrmModule.forFeature(ORDER_INTAKE_ENTITIES)] : [],
  controllers: [OrderIntakeController],
  providers: [
    OrderCsvValidatorService,
    GetOrderIntakeRunUseCase,
    ProcessOrderIntakeRunUseCase,
    RecordS3IntakeUseCase,
    ReplayOrderIntakeRunUseCase,
    OrderIntakeWorker,
    OrderIntakeSignatureGuard,
    OperatorRoleGuard,
    InMemoryOrderIntakeAttemptStoreAdapter,
    FixtureObjectStorageAdapter,
    ...(useTypeOrmPersistence ? [TypeOrmOrderIntakeAttemptStoreAdapter] : []),
    ...(useS3ObjectStorage ? [S3ObjectStorageAdapter] : []),
    {
      provide: CLOCK_PORT,
      useClass: SystemClockAdapter
    },
    {
      provide: ID_GENERATOR_PORT,
      useClass: CryptoIdGeneratorAdapter
    },
    {
      provide: OBJECT_STORAGE_PORT,
      useExisting: useS3ObjectStorage ? S3ObjectStorageAdapter : FixtureObjectStorageAdapter
    },
    {
      provide: ORDER_INTAKE_ATTEMPT_STORE,
      useExisting: useTypeOrmPersistence
        ? TypeOrmOrderIntakeAttemptStoreAdapter
        : InMemoryOrderIntakeAttemptStoreAdapter
    },
    {
      provide: ORDER_INTAKE_QUEUE,
      useClass: InMemoryOrderIntakeQueueAdapter
    },
    {
      provide: ORDER_REFERENCE_DATA_PORT,
      useClass: FixtureOrderReferenceDataAdapter
    }
  ],
  exports: [
    RecordS3IntakeUseCase,
    GetOrderIntakeRunUseCase,
    ReplayOrderIntakeRunUseCase,
    ProcessOrderIntakeRunUseCase
  ]
})
export class OrderIntakeModule {}
