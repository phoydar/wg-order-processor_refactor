import { OrderIntakeStatus } from '../src/order-intake/domain/order-intake-status'
import { InMemoryOrderIntakeAttemptStoreAdapter } from '../src/order-intake/infrastructure/persistence/in-memory-order-intake-attempt-store.adapter'
import { InMemoryOrderIntakeQueueAdapter } from '../src/order-intake/infrastructure/queues/in-memory-order-intake-queue.adapter'
import { RecordS3IntakeUseCase } from '../src/order-intake/application/use-cases/record-s3-intake.use-case'
import { ProcessOrderIntakeRunUseCase } from '../src/order-intake/application/use-cases/process-order-intake-run.use-case'
import { FixtureObjectStorageAdapter } from '../src/order-intake/infrastructure/object-storage/fixture-object-storage.adapter'
import { FixtureOrderReferenceDataAdapter } from '../src/order-intake/infrastructure/reference-data/fixture-order-reference-data.adapter'
import { OrderCsvValidatorService } from '../src/order-intake/application/services/order-csv-validator.service'
import { ClockPort } from '../src/shared/ports/clock.port'
import { IdGeneratorPort } from '../src/shared/ports/id-generator.port'

class FixedClock implements ClockPort {
  now(): Date {
    return new Date('2026-05-22T12:00:00.000Z')
  }
}

class SequentialIds implements IdGeneratorPort {
  private next = 1

  generate(prefix = 'id'): string {
    return `${prefix}_${this.next++}`
  }
}

const validCsv = [
  'SalesOrderNumber,CustomerCode,SKU,Quantity,ShipToName,ShipToAddress1,ShipToCity,ShipToState,ShipToZip,ShipVia,RequestedShipDate,PosterCheckEnabled',
  'SO-1,GOVDOCS,SKU-001,2,Jane Doe,1 Main St,New York,NY,10001,UPS Ground,2026-05-22,false'
].join('\n')

function command() {
  return {
    receivedAt: new Date('2026-05-19T19:20:57.752Z'),
    event: {
      name: 'ObjectCreated:Put',
      time: new Date('2026-05-19T19:14:29.614Z'),
      region: 'us-east-1',
      sequencer: '006A0CB69593388E68'
    },
    source: {
      bucket: 'print-vendor-data-transfer-shared',
      key: 'wallace/govdocs-uploads/20260519_Daily_Large_WG.csv',
      eTag: '08a476c7f014a3305527487063419863',
      size: 142006
    },
    copy: {
      bucket: 'govdocs-new-orders',
      key: '20260519_Daily_Large_WG.csv'
    },
    file: {
      name: '20260519_Daily_Large_WG.csv',
      contentType: 'text/csv',
      contentLength: 142006
    }
  }
}

describe('RecordS3IntakeUseCase', () => {
  it('returns the existing in-flight run for duplicate Lambda delivery', async () => {
    const store = new InMemoryOrderIntakeAttemptStoreAdapter()
    const queue = new InMemoryOrderIntakeQueueAdapter()
    const useCase = new RecordS3IntakeUseCase(store, queue, new SequentialIds(), new FixedClock())

    const first = await useCase.execute(command())
    const second = await useCase.execute(command())

    expect(second).toEqual({
      ...first,
      reusedExistingRun: true
    })
    expect(queue.getEnqueuedRunIds()).toEqual([first.runId])
  })

  it('creates a new run when the previous run failed validation', async () => {
    const store = new InMemoryOrderIntakeAttemptStoreAdapter()
    const queue = new InMemoryOrderIntakeQueueAdapter()
    const ids = new SequentialIds()
    const clock = new FixedClock()
    const useCase = new RecordS3IntakeUseCase(store, queue, ids, clock)

    const first = await useCase.execute(command())
    await store.transitionRun({
      runId: first.runId,
      toStatus: OrderIntakeStatus.ValidationFailed,
      reason: 'CSV validation failed',
      now: clock.now(),
      transitionId: ids.generate('transition')
    })

    const second = await useCase.execute(command())

    expect(second.runId).not.toBe(first.runId)
    expect(second.reusedExistingRun).toBe(false)
    expect(queue.getEnqueuedRunIds()).toEqual([first.runId, second.runId])
  })
})

describe('ProcessOrderIntakeRunUseCase', () => {
  it('validates a copied CSV and records a transition log', async () => {
    const store = new InMemoryOrderIntakeAttemptStoreAdapter()
    const queue = new InMemoryOrderIntakeQueueAdapter()
    const ids = new SequentialIds()
    const clock = new FixedClock()
    const storage = new FixtureObjectStorageAdapter()
    const validator = new OrderCsvValidatorService(new FixtureOrderReferenceDataAdapter())
    const record = new RecordS3IntakeUseCase(store, queue, ids, clock)
    const process = new ProcessOrderIntakeRunUseCase(store, storage, ids, clock, validator)

    storage.putText({ bucket: 'govdocs-new-orders', key: '20260519_Daily_Large_WG.csv' }, validCsv)
    const result = await record.execute(command())

    await process.execute(result.runId)

    const details = await store.getRunDetails(result.runId)
    expect(details?.run.status).toBe(OrderIntakeStatus.Validated)
    expect(details?.validationErrors).toEqual([])
    expect(details?.transitions.map((transition) => transition.toStatus)).toEqual([
      OrderIntakeStatus.Received,
      OrderIntakeStatus.Copied,
      OrderIntakeStatus.Processing,
      OrderIntakeStatus.Validated
    ])
  })

  it('records validation errors without creating downstream orders', async () => {
    const store = new InMemoryOrderIntakeAttemptStoreAdapter()
    const queue = new InMemoryOrderIntakeQueueAdapter()
    const ids = new SequentialIds()
    const clock = new FixedClock()
    const storage = new FixtureObjectStorageAdapter()
    const validator = new OrderCsvValidatorService(new FixtureOrderReferenceDataAdapter())
    const record = new RecordS3IntakeUseCase(store, queue, ids, clock)
    const process = new ProcessOrderIntakeRunUseCase(store, storage, ids, clock, validator)
    const invalidCsv = validCsv.replace('SKU-001', 'UNKNOWN-SKU')

    storage.putText({ bucket: 'govdocs-new-orders', key: '20260519_Daily_Large_WG.csv' }, invalidCsv)
    const result = await record.execute(command())

    await process.execute(result.runId)

    const details = await store.getRunDetails(result.runId)
    expect(details?.run.status).toBe(OrderIntakeStatus.ValidationFailed)
    expect(details?.validationErrors).toEqual([
      {
        row: 2,
        column: 'SKU',
        code: 'unknown_sku',
        message: 'Unknown SKU: UNKNOWN-SKU'
      }
    ])
  })
})
