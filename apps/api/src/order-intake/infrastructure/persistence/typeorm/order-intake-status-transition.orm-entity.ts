import { Column, Entity, JoinColumn, ManyToOne, PrimaryColumn } from 'typeorm'
import { OrderIntakeStatus } from '../../../domain/order-intake-status'
import { OrderIntakeRunOrmEntity } from './order-intake-run.orm-entity'

@Entity({ name: 'order_intake_status_transitions' })
export class OrderIntakeStatusTransitionOrmEntity {
  @PrimaryColumn({ type: 'varchar', length: 80 })
  id!: string

  @Column({ name: 'run_id', type: 'varchar', length: 80 })
  runId!: string

  @ManyToOne(() => OrderIntakeRunOrmEntity, (run) => run.transitions)
  @JoinColumn({ name: 'run_id' })
  run!: OrderIntakeRunOrmEntity

  @Column({ name: 'from_status', type: 'varchar', length: 40, nullable: true })
  fromStatus?: OrderIntakeStatus

  @Column({ name: 'to_status', type: 'varchar', length: 40 })
  toStatus!: OrderIntakeStatus

  @Column({ type: 'text', nullable: true })
  reason?: string

  @Column({ name: 'created_at', type: 'timestamptz' })
  createdAt!: Date
}
