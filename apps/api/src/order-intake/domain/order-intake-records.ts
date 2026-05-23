import { OrderIntakeStatus } from './order-intake-status'
import { OrderIntakeValidationError } from './validation-error'

export interface OrderIntakeSourceRecord {
  id: string
  identityKey: string
  sourceBucket: string
  sourceKey: string
  sourceETag: string
  sourceSize?: number
  createdAt: Date
  updatedAt: Date
}

export interface OrderIntakeRunRecord {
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
  createdAt: Date
  updatedAt: Date
  failureReason?: string
}

export interface OrderIntakeStatusTransitionRecord {
  id: string
  runId: string
  fromStatus?: OrderIntakeStatus
  toStatus: OrderIntakeStatus
  reason?: string
  createdAt: Date
}

export interface OrderIntakeRunWithSource {
  source: OrderIntakeSourceRecord
  run: OrderIntakeRunRecord
}

export interface OrderIntakeRunDetails extends OrderIntakeRunWithSource {
  transitions: OrderIntakeStatusTransitionRecord[]
  validationErrors: OrderIntakeValidationError[]
}
