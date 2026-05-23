import { Module } from '@nestjs/common'
import { DatabaseModule } from './database/database.module'
import { OrderIntakeModule } from './order-intake/order-intake.module'

@Module({
  imports: [DatabaseModule, OrderIntakeModule]
})
export class AppModule {}
