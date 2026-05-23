import { Inject, Injectable } from '@nestjs/common'
import { CLOCK_PORT, ClockPort } from '../../../shared/ports/clock.port'
import {
  ID_GENERATOR_PORT,
  IdGeneratorPort
} from '../../../shared/ports/id-generator.port'
import { SourceObjectIdentity } from '../../domain/source-object-identity'
import { OrderIntakeStatus } from '../../domain/order-intake-status'
import { RecordS3IntakeCommand } from '../commands/record-s3-intake.command'
import {
  ORDER_INTAKE_ATTEMPT_STORE,
  OrderIntakeAttemptStorePort
} from '../ports/order-intake-attempt-store.port'
import {
  ORDER_INTAKE_QUEUE,
  OrderIntakeQueuePort
} from '../ports/order-intake-queue.port'
import { RecordS3IntakeResult } from '../results/record-s3-intake.result'

@Injectable()
export class RecordS3IntakeUseCase {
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

  async execute(command: RecordS3IntakeCommand): Promise<RecordS3IntakeResult> {
    const now = this.clock.now()
    const identity = SourceObjectIdentity.create(command.source)
    let source = await this.store.findSourceByIdentity(identity.toKey())

    if (!source) {
      source = await this.store.createSource({
        id: this.ids.generate('src'),
        identityKey: identity.toKey(),
        sourceBucket: command.source.bucket,
        sourceKey: command.source.key,
        sourceETag: command.source.eTag,
        sourceSize: command.source.size,
        now
      })
    }

    const latestRun = await this.store.findLatestRunForSource(source.id)
    if (latestRun && latestRun.status !== OrderIntakeStatus.ValidationFailed) {
      return {
        sourceId: source.id,
        runId: latestRun.id,
        status: latestRun.status,
        reusedExistingRun: true
      }
    }

    const run = await this.store.createRun({
      id: this.ids.generate('run'),
      sourceId: source.id,
      attemptNumber: latestRun ? latestRun.attemptNumber + 1 : 1,
      status: OrderIntakeStatus.Received,
      copyBucket: command.copy.bucket,
      copyKey: command.copy.key,
      fileName: command.file.name,
      contentType: command.file.contentType,
      contentLength: command.file.contentLength,
      receivedAt: command.receivedAt,
      eventName: command.event.name,
      eventTime: command.event.time,
      eventRegion: command.event.region,
      eventSequencer: command.event.sequencer,
      now
    })

    await this.queue.enqueueRun(run.id)

    return {
      sourceId: source.id,
      runId: run.id,
      status: run.status,
      reusedExistingRun: false
    }
  }
}
