import { Inject, Injectable, NotFoundException } from '@nestjs/common'
import {
  ORDER_INTAKE_ATTEMPT_STORE,
  OrderIntakeAttemptStorePort
} from '../ports/order-intake-attempt-store.port'

@Injectable()
export class GetOrderIntakeRunUseCase {
  constructor(
    @Inject(ORDER_INTAKE_ATTEMPT_STORE)
    private readonly store: OrderIntakeAttemptStorePort
  ) {}

  async execute(runId: string) {
    const details = await this.store.getRunDetails(runId)
    if (!details) {
      throw new NotFoundException(`Order intake run not found: ${runId}`)
    }

    return details
  }
}
