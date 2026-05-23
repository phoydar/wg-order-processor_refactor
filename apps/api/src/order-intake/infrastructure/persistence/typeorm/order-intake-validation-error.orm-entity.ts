import { Column, Entity, JoinColumn, ManyToOne, PrimaryColumn } from 'typeorm'
import { OrderIntakeRunOrmEntity } from './order-intake-run.orm-entity'

@Entity({ name: 'order_intake_validation_errors' })
export class OrderIntakeValidationErrorOrmEntity {
  @PrimaryColumn({ type: 'varchar', length: 80 })
  id!: string

  @Column({ name: 'run_id', type: 'varchar', length: 80 })
  runId!: string

  @ManyToOne(() => OrderIntakeRunOrmEntity, (run) => run.validationErrors)
  @JoinColumn({ name: 'run_id' })
  run!: OrderIntakeRunOrmEntity

  @Column({ type: 'integer' })
  row!: number

  @Column({ type: 'varchar', length: 255 })
  column!: string

  @Column({ type: 'varchar', length: 120 })
  code!: string

  @Column({ type: 'text' })
  message!: string
}
