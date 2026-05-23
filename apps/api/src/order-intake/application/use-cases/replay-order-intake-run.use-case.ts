import { Inject, Injectable, NotFoundException } from '@nestjs/common'
import { CLOCK_PORT, ClockPort } from '../../../shared/ports/clock.port'
import {
  ID_GENERATOR_PORT,
  IdGeneratorPort
} from '../../../shared/ports/id-generator.port'
import { OrderIntakeStatus } from '../../domain/order-intake-status'
import {
  ORDER_INTAKE_ATTEMPT_STORE,
  OrderIntakeAttemptStorePort
} from '../ports/order-intake-attempt-store.port'
import {
  ORDER_INTAKE_QUEUE,
  OrderIntakeQueuePort
} from '../ports/order-intake-queue.port'

@Injectable()
export class ReplayOrderIntakeRunUseCase {
  constructor(
    @Inject(ORDER_INTAKE_ATTEMPT_STORE)
    private readonly store: OrderIntakeAttemptStorePort,
    @Inject(ORDER_INTAKE_QUEUE)
    private readonly queue: OrderIntakeQueuePort,
    @Inject(ID_GENERATOR_PORT)
    private readonly ids: IdGeneratorPort,
    @Inject(CLOCK_PORT)
    private readonly clock: ClockPort
  ) {}

  async execute(runId: string) {
    const details = await this.store.getRunDetails(runId)
    if (!details) {
      throw new NotFoundException(`Order intake run not found: ${runId}`)
    }

    const now = this.clock.now()
    const newRun = await this.store.createRun({
      id: this.ids.generate('run'),
      sourceId: details.source.id,
      attemptNumber: details.run.attemptNumber + 1,
      status: OrderIntakeStatus.Received,
      copyBucket: details.run.copyBucket,
      copyKey: details.run.copyKey,
      fileName: details.run.fileName,
      contentType: details.run.contentType,
      contentLength: details.run.contentLength,
      receivedAt: now,
      eventName: details.run.eventName,
      eventTime: details.run.eventTime,
      eventRegion: details.run.eventRegion,
      eventSequencer: details.run.eventSequencer,
      now
    })

    await this.queue.enqueueRun(newRun.id)

    return {
      sourceId: details.source.id,
      runId: newRun.id,
      status: newRun.status,
      reusedExistingRun: false
    }
  }
}
