import { Injectable } from '@nestjs/common'
import { OrderIntakeStatus } from '../../domain/order-intake-status'
import {
  OrderIntakeRunDetails,
  OrderIntakeRunRecord,
  OrderIntakeRunWithSource,
  OrderIntakeSourceRecord,
  OrderIntakeStatusTransitionRecord
} from '../../domain/order-intake-records'
import { OrderIntakeValidationError } from '../../domain/validation-error'
import {
  CreateRunInput,
  CreateSourceInput,
  OrderIntakeAttemptStorePort
} from '../../application/ports/order-intake-attempt-store.port'

@Injectable()
export class InMemoryOrderIntakeAttemptStoreAdapter
  implements OrderIntakeAttemptStorePort
{
  private readonly sources = new Map<string, OrderIntakeSourceRecord>()
  private readonly runs = new Map<string, OrderIntakeRunRecord>()
  private readonly validationErrors = new Map<string, OrderIntakeValidationError[]>()
  private readonly transitions = new Map<string, OrderIntakeStatusTransitionRecord[]>()

  async findSourceByIdentity(identityKey: string): Promise<OrderIntakeSourceRecord | undefined> {
    return [...this.sources.values()].find((source) => source.identityKey === identityKey)
  }

  async findLatestRunForSource(sourceId: string): Promise<OrderIntakeRunRecord | undefined> {
    return [...this.runs.values()]
      .filter((run) => run.sourceId === sourceId)
      .sort((a, b) => b.attemptNumber - a.attemptNumber)[0]
  }

  async createSource(input: CreateSourceInput): Promise<OrderIntakeSourceRecord> {
    const source: OrderIntakeSourceRecord = {
      id: input.id,
      identityKey: input.identityKey,
      sourceBucket: input.sourceBucket,
      sourceKey: input.sourceKey,
      sourceETag: input.sourceETag,
      sourceSize: input.sourceSize,
      createdAt: input.now,
      updatedAt: input.now
    }

    this.sources.set(source.id, source)
    return source
  }

  async createRun(input: CreateRunInput): Promise<OrderIntakeRunRecord> {
    const run: OrderIntakeRunRecord = {
      id: input.id,
      sourceId: input.sourceId,
      attemptNumber: input.attemptNumber,
      status: input.status,
      copyBucket: input.copyBucket,
      copyKey: input.copyKey,
      fileName: input.fileName,
      contentType: input.contentType,
      contentLength: input.contentLength,
      receivedAt: input.receivedAt,
      eventName: input.eventName,
      eventTime: input.eventTime,
      eventRegion: input.eventRegion,
      eventSequencer: input.eventSequencer,
      createdAt: input.now,
      updatedAt: input.now
    }

    this.runs.set(run.id, run)
    this.transitions.set(run.id, [
      {
        id: `${run.id}:initial`,
        runId: run.id,
        toStatus: input.status,
        reason: 'Intake run created',
        createdAt: input.now
      }
    ])
    return run
  }

  async findRun(runId: string): Promise<OrderIntakeRunWithSource | undefined> {
    const run = this.runs.get(runId)
    if (!run) {
      return undefined
    }

    const source = this.sources.get(run.sourceId)
    if (!source) {
      return undefined
    }

    return { source, run }
  }

  async getRunDetails(runId: string): Promise<OrderIntakeRunDetails | undefined> {
    const run = await this.findRun(runId)
    if (!run) {
      return undefined
    }

    return {
      ...run,
      transitions: [...(this.transitions.get(runId) ?? [])],
      validationErrors: [...(this.validationErrors.get(runId) ?? [])]
    }
  }

  async transitionRun(input: {
    runId: string
    toStatus: OrderIntakeStatus
    reason?: string
    now: Date
    transitionId: string
  }): Promise<OrderIntakeRunRecord> {
    const run = this.runs.get(input.runId)
    if (!run) {
      throw new Error(`Order intake run not found: ${input.runId}`)
    }

    const fromStatus = run.status
    const updated: OrderIntakeRunRecord = {
      ...run,
      status: input.toStatus,
      updatedAt: input.now,
      failureReason: input.toStatus === OrderIntakeStatus.Failed ? input.reason : run.failureReason
    }

    this.runs.set(input.runId, updated)
    const runTransitions = this.transitions.get(input.runId) ?? []
    runTransitions.push({
      id: input.transitionId,
      runId: input.runId,
      fromStatus,
      toStatus: input.toStatus,
      reason: input.reason,
      createdAt: input.now
    })
    this.transitions.set(input.runId, runTransitions)

    return updated
  }

  async replaceValidationErrors(
    runId: string,
    errors: OrderIntakeValidationError[]
  ): Promise<void> {
    this.validationErrors.set(runId, [...errors])
  }

  async listTransitions(runId: string): Promise<OrderIntakeStatusTransitionRecord[]> {
    return [...(this.transitions.get(runId) ?? [])]
  }

  reset(): void {
    this.sources.clear()
    this.runs.clear()
    this.validationErrors.clear()
    this.transitions.clear()
  }
}
