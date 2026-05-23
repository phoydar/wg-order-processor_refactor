import { Injectable } from '@nestjs/common'
import { InjectRepository } from '@nestjs/typeorm'
import { randomUUID } from 'node:crypto'
import { DataSource, Repository } from 'typeorm'
import {
  CreateRunInput,
  CreateSourceInput,
  OrderIntakeAttemptStorePort
} from '../../../application/ports/order-intake-attempt-store.port'
import { OrderIntakeRunRecord, OrderIntakeRunWithSource } from '../../../domain/order-intake-records'
import { OrderIntakeStatus } from '../../../domain/order-intake-status'
import { OrderIntakeValidationError } from '../../../domain/validation-error'
import { OrderIntakeRunOrmEntity } from './order-intake-run.orm-entity'
import { OrderIntakeSourceOrmEntity } from './order-intake-source.orm-entity'
import { OrderIntakeStatusTransitionOrmEntity } from './order-intake-status-transition.orm-entity'
import { OrderIntakeValidationErrorOrmEntity } from './order-intake-validation-error.orm-entity'

@Injectable()
export class TypeOrmOrderIntakeAttemptStoreAdapter implements OrderIntakeAttemptStorePort {
  constructor(
    private readonly dataSource: DataSource,
    @InjectRepository(OrderIntakeSourceOrmEntity)
    private readonly sources: Repository<OrderIntakeSourceOrmEntity>,
    @InjectRepository(OrderIntakeRunOrmEntity)
    private readonly runs: Repository<OrderIntakeRunOrmEntity>,
    @InjectRepository(OrderIntakeStatusTransitionOrmEntity)
    private readonly transitions: Repository<OrderIntakeStatusTransitionOrmEntity>,
    @InjectRepository(OrderIntakeValidationErrorOrmEntity)
    private readonly validationErrors: Repository<OrderIntakeValidationErrorOrmEntity>
  ) {}

  async findSourceByIdentity(identityKey: string) {
    const source = await this.sources.findOne({ where: { identityKey } })
    return source ? this.mapSource(source) : undefined
  }

  async findLatestRunForSource(sourceId: string) {
    const run = await this.runs.findOne({
      where: { sourceId },
      order: { attemptNumber: 'DESC' }
    })

    return run ? this.mapRun(run) : undefined
  }

  async createSource(input: CreateSourceInput) {
    const source = this.sources.create({
      id: input.id,
      identityKey: input.identityKey,
      sourceBucket: input.sourceBucket,
      sourceKey: input.sourceKey,
      sourceETag: input.sourceETag,
      sourceSize: input.sourceSize,
      createdAt: input.now,
      updatedAt: input.now
    })

    return this.mapSource(await this.sources.save(source))
  }

  async createRun(input: CreateRunInput) {
    return this.dataSource.transaction(async (manager) => {
      const runRepository = manager.getRepository(OrderIntakeRunOrmEntity)
      const transitionRepository = manager.getRepository(OrderIntakeStatusTransitionOrmEntity)

      const run = runRepository.create({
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
      })

      const savedRun = await runRepository.save(run)
      await transitionRepository.save(
        transitionRepository.create({
          id: `${savedRun.id}:initial`,
          runId: savedRun.id,
          toStatus: input.status,
          reason: 'Intake run created',
          createdAt: input.now
        })
      )

      return this.mapRun(savedRun)
    })
  }

  async findRun(runId: string): Promise<OrderIntakeRunWithSource | undefined> {
    const run = await this.runs.findOne({
      where: { id: runId },
      relations: { source: true }
    })

    if (!run) {
      return undefined
    }

    return {
      source: this.mapSource(run.source),
      run: this.mapRun(run)
    }
  }

  async getRunDetails(runId: string) {
    const run = await this.findRun(runId)
    if (!run) {
      return undefined
    }

    const [transitions, validationErrors] = await Promise.all([
      this.transitions.find({
        where: { runId },
        order: { createdAt: 'ASC' }
      }),
      this.validationErrors.find({
        where: { runId },
        order: { row: 'ASC', column: 'ASC' }
      })
    ])

    return {
      ...run,
      transitions: transitions.map((transition) => ({
        id: transition.id,
        runId: transition.runId,
        fromStatus: transition.fromStatus,
        toStatus: transition.toStatus,
        reason: transition.reason,
        createdAt: transition.createdAt
      })),
      validationErrors: validationErrors.map((error) => ({
        row: error.row,
        column: error.column,
        code: error.code,
        message: error.message
      }))
    }
  }

  async transitionRun(input: {
    runId: string
    toStatus: OrderIntakeStatus
    reason?: string
    now: Date
    transitionId: string
  }): Promise<OrderIntakeRunRecord> {
    return this.dataSource.transaction(async (manager) => {
      const runRepository = manager.getRepository(OrderIntakeRunOrmEntity)
      const transitionRepository = manager.getRepository(OrderIntakeStatusTransitionOrmEntity)
      const run = await runRepository.findOneByOrFail({ id: input.runId })
      const fromStatus = run.status

      run.status = input.toStatus
      run.updatedAt = input.now
      if (input.toStatus === OrderIntakeStatus.Failed) {
        run.failureReason = input.reason
      }

      const savedRun = await runRepository.save(run)
      await transitionRepository.save(
        transitionRepository.create({
          id: input.transitionId,
          runId: input.runId,
          fromStatus,
          toStatus: input.toStatus,
          reason: input.reason,
          createdAt: input.now
        })
      )

      return this.mapRun(savedRun)
    })
  }

  async replaceValidationErrors(
    runId: string,
    errors: OrderIntakeValidationError[]
  ): Promise<void> {
    await this.dataSource.transaction(async (manager) => {
      const validationErrorRepository = manager.getRepository(OrderIntakeValidationErrorOrmEntity)
      await validationErrorRepository.delete({ runId })
      if (errors.length === 0) {
        return
      }

      await validationErrorRepository.save(
        errors.map((error) =>
          validationErrorRepository.create({
            id: `verr_${randomUUID()}`,
            runId,
            row: error.row,
            column: error.column,
            code: error.code,
            message: error.message
          })
        )
      )
    })
  }

  async listTransitions(runId: string) {
    const transitions = await this.transitions.find({
      where: { runId },
      order: { createdAt: 'ASC' }
    })

    return transitions.map((transition) => ({
      id: transition.id,
      runId: transition.runId,
      fromStatus: transition.fromStatus,
      toStatus: transition.toStatus,
      reason: transition.reason,
      createdAt: transition.createdAt
    }))
  }

  private mapSource(source: OrderIntakeSourceOrmEntity) {
    return {
      id: source.id,
      identityKey: source.identityKey,
      sourceBucket: source.sourceBucket,
      sourceKey: source.sourceKey,
      sourceETag: source.sourceETag,
      sourceSize: source.sourceSize,
      createdAt: source.createdAt,
      updatedAt: source.updatedAt
    }
  }

  private mapRun(run: OrderIntakeRunOrmEntity): OrderIntakeRunRecord {
    return {
      id: run.id,
      sourceId: run.sourceId,
      attemptNumber: run.attemptNumber,
      status: run.status,
      copyBucket: run.copyBucket,
      copyKey: run.copyKey,
      fileName: run.fileName,
      contentType: run.contentType,
      contentLength: run.contentLength,
      receivedAt: run.receivedAt,
      eventName: run.eventName,
      eventTime: run.eventTime,
      eventRegion: run.eventRegion,
      eventSequencer: run.eventSequencer,
      createdAt: run.createdAt,
      updatedAt: run.updatedAt,
      failureReason: run.failureReason
    }
  }
}
