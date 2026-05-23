export const ORDER_INTAKE_QUEUE = Symbol('ORDER_INTAKE_QUEUE')

export type OrderIntakeRunHandler = (runId: string) => Promise<void>

export interface OrderIntakeQueuePort {
  enqueueRun(runId: string): Promise<void>
}

export interface RegisterableOrderIntakeQueuePort extends OrderIntakeQueuePort {
  registerHandler(handler: OrderIntakeRunHandler): void
}
