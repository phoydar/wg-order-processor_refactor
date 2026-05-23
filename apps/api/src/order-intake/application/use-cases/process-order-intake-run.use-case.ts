import { Inject, Injectable } from '@nestjs/common'
import { CLOCK_PORT, ClockPort } from '../../../shared/ports/clock.port'
import {
  ID_GENERATOR_PORT,
  IdGeneratorPort
} from '../../../shared/ports/id-generator.port'
import {
  OBJECT_STORAGE_PORT,
  ObjectStoragePort
} from '../../../shared/ports/object-storage.port'
import { OrderIntakeStatus } from '../../domain/order-intake-status'
import {
  ORDER_INTAKE_ATTEMPT_STORE,
  OrderIntakeAttemptStorePort
} from '../ports/order-intake-attempt-store.port'
import { OrderCsvValidatorService } from '../services/order-csv-validator.service'

@Injectable()
export class ProcessOrderIntakeRunUseCase {
  constructor(
    @Inject(ORDER_INTAKE_ATTEMPT_STORE)
    private readonly store: OrderIntakeAttemptStorePort,
    @Inject(OBJECT_STORAGE_PORT)
    private readonly objectStorage: ObjectStoragePort,
    @Inject(ID_GENERATOR_PORT)
    private readonly ids: IdGeneratorPort,
    @Inject(CLOCK_PORT)
    private readonly clock: ClockPort,
    private readonly validator: OrderCsvValidatorService
  ) {}

  async execute(runId: string): Promise<void> {
    const runWithSource = await this.store.findRun(runId)
    if (!runWithSource) {
      throw new Error(`Order intake run not found: ${runId}`)
    }

    try {
      await this.transition(runId, OrderIntakeStatus.Copied, 'Copied object is available for application processing')
      const csvText = await this.objectStorage.readText({
        bucket: runWithSource.run.copyBucket,
        key: runWithSource.run.copyKey
      })

      await this.transition(runId, OrderIntakeStatus.Processing, 'CSV validation started')
      const errors = await this.validator.validate(csvText)

      await this.store.replaceValidationErrors(runId, errors)
      if (errors.length > 0) {
        await this.transition(runId, OrderIntakeStatus.ValidationFailed, 'CSV validation failed')
        return
      }

      await this.transition(runId, OrderIntakeStatus.Validated, 'CSV validation passed')
    } catch (error) {
      await this.transition(
        runId,
        OrderIntakeStatus.Failed,
        error instanceof Error ? error.message : 'Order intake processing failed'
      )
    }
  }

  private async transition(
    runId: string,
    toStatus: OrderIntakeStatus,
    reason: string
  ): Promise<void> {
    await this.store.transitionRun({
      runId,
      toStatus,
      reason,
      now: this.clock.now(),
      transitionId: this.ids.generate('transition')
    })
  }
}
