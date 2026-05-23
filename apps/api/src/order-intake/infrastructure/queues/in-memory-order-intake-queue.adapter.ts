import { Injectable } from '@nestjs/common'
import {
  OrderIntakeRunHandler,
  RegisterableOrderIntakeQueuePort
} from '../../application/ports/order-intake-queue.port'

@Injectable()
export class InMemoryOrderIntakeQueueAdapter implements RegisterableOrderIntakeQueuePort {
  private handler?: OrderIntakeRunHandler
  private readonly enqueuedRunIds: string[] = []

  registerHandler(handler: OrderIntakeRunHandler): void {
    this.handler = handler
  }

  async enqueueRun(runId: string): Promise<void> {
    this.enqueuedRunIds.push(runId)
    if (!this.handler) {
      return
    }

    setImmediate(() => {
      void this.handler?.(runId)
    })
  }

  getEnqueuedRunIds(): string[] {
    return [...this.enqueuedRunIds]
  }

  reset(): void {
    this.enqueuedRunIds.length = 0
    this.handler = undefined
  }
}
