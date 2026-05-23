import { OrderIntakeStatus } from '../../domain/order-intake-status'
import {
  OrderIntakeRunDetails,
  OrderIntakeRunRecord,
  OrderIntakeRunWithSource,
  OrderIntakeSourceRecord,
  OrderIntakeStatusTransitionRecord
} from '../../domain/order-intake-records'
import { OrderIntakeValidationError } from '../../domain/validation-error'

export const ORDER_INTAKE_ATTEMPT_STORE = Symbol('ORDER_INTAKE_ATTEMPT_STORE')

export interface CreateSourceInput {
  id: string
  identityKey: string
  sourceBucket: string
  sourceKey: string
  sourceETag: string
  sourceSize?: number
  now: Date
}

export interface CreateRunInput {
  id: string
  sourceId: string
  attemptNumber: number
  status: OrderIntakeStatus
  copyBucket: string
  copyKey: string
  fileName: string
  contentType?: string
  contentLength?: number
  receivedAt: Date
  eventName?: string
  eventTime?: Date
  eventRegion?: string
  eventSequencer?: string
  now: Date
}

export interface OrderIntakeAttemptStorePort {
  findSourceByIdentity(identityKey: string): Promise<OrderIntakeSourceRecord | undefined>
  findLatestRunForSource(sourceId: string): Promise<OrderIntakeRunRecord | undefined>
  createSource(input: CreateSourceInput): Promise<OrderIntakeSourceRecord>
  createRun(input: CreateRunInput): Promise<OrderIntakeRunRecord>
  findRun(runId: string): Promise<OrderIntakeRunWithSource | undefined>
  getRunDetails(runId: string): Promise<OrderIntakeRunDetails | undefined>
  transitionRun(input: {
    runId: string
    toStatus: OrderIntakeStatus
    reason?: string
    now: Date
    transitionId: string
  }): Promise<OrderIntakeRunRecord>
  replaceValidationErrors(runId: string, errors: OrderIntakeValidationError[]): Promise<void>
  listTransitions(runId: string): Promise<OrderIntakeStatusTransitionRecord[]>
}
