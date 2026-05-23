import { OrderIntakeStatus } from '../../domain/order-intake-status'

export interface RecordS3IntakeResult {
  sourceId: string
  runId: string
  status: OrderIntakeStatus
  reusedExistingRun: boolean
}
