export enum OrderIntakeStatus {
  Received = 'received',
  Copied = 'copied',
  Processing = 'processing',
  ValidationFailed = 'validation_failed',
  Validated = 'validated',
  Processed = 'processed',
  Failed = 'failed'
}

export const REUSABLE_INTAKE_STATUSES = new Set<OrderIntakeStatus>([
  OrderIntakeStatus.Received,
  OrderIntakeStatus.Copied,
  OrderIntakeStatus.Processing,
  OrderIntakeStatus.Validated,
  OrderIntakeStatus.Processed
])
