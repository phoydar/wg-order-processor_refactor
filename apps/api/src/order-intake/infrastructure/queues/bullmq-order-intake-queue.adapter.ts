import { Queue } from 'bullmq'
import { OrderIntakeQueuePort } from '../../application/ports/order-intake-queue.port'

export class BullMqOrderIntakeQueueAdapter implements OrderIntakeQueuePort {
  constructor(private readonly queue: Queue) {}

  async enqueueRun(runId: string): Promise<void> {
    await this.queue.add(
      'process-order-intake-run',
      { runId },
      {
        jobId: `order-intake:${runId}`,
        attempts: 3,
        backoff: {
          type: 'exponential',
          delay: 5000
        },
        removeOnComplete: 1000,
        removeOnFail: false
      }
    )
  }
}
