import { Inject, Injectable, OnModuleInit } from '@nestjs/common'
import { ProcessOrderIntakeRunUseCase } from '../../application/use-cases/process-order-intake-run.use-case'
import {
  ORDER_INTAKE_QUEUE,
  RegisterableOrderIntakeQueuePort
} from '../../application/ports/order-intake-queue.port'

function isRegisterableQueue(queue: unknown): queue is RegisterableOrderIntakeQueuePort {
  return (
    typeof queue === 'object' &&
    queue !== null &&
    'registerHandler' in queue &&
    typeof (queue as RegisterableOrderIntakeQueuePort).registerHandler === 'function'
  )
}

@Injectable()
export class OrderIntakeWorker implements OnModuleInit {
  constructor(
    @Inject(ORDER_INTAKE_QUEUE)
    private readonly queue: unknown,
    private readonly processRun: ProcessOrderIntakeRunUseCase
  ) {}

  onModuleInit(): void {
    if (isRegisterableQueue(this.queue)) {
      this.queue.registerHandler((runId) => this.processRun.execute(runId))
    }
  }
}
