import {
  Column,
  CreateDateColumn,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  OneToMany,
  PrimaryColumn,
  UpdateDateColumn
} from 'typeorm'
import { OrderIntakeStatus } from '../../../domain/order-intake-status'
import { OrderIntakeSourceOrmEntity } from './order-intake-source.orm-entity'
import { OrderIntakeStatusTransitionOrmEntity } from './order-intake-status-transition.orm-entity'
import { OrderIntakeValidationErrorOrmEntity } from './order-intake-validation-error.orm-entity'

@Entity({ name: 'order_intake_runs' })
@Index(['sourceId', 'attemptNumber'], { unique: true })
export class OrderIntakeRunOrmEntity {
  @PrimaryColumn({ type: 'varchar', length: 80 })
  id!: string

  @Column({ name: 'source_id', type: 'varchar', length: 80 })
  sourceId!: string

  @ManyToOne(() => OrderIntakeSourceOrmEntity, (source) => source.runs)
  @JoinColumn({ name: 'source_id' })
  source!: OrderIntakeSourceOrmEntity

  @Column({ name: 'attempt_number', type: 'integer' })
  attemptNumber!: number

  @Column({ type: 'varchar', length: 40 })
  status!: OrderIntakeStatus

  @Column({ name: 'copy_bucket', type: 'varchar', length: 255 })
  copyBucket!: string

  @Column({ name: 'copy_key', type: 'varchar', length: 1024 })
  copyKey!: string

  @Column({ name: 'file_name', type: 'varchar', length: 512 })
  fileName!: string

  @Column({ name: 'content_type', type: 'varchar', length: 120, nullable: true })
  contentType?: string

  @Column({ name: 'content_length', type: 'integer', nullable: true })
  contentLength?: number

  @Column({ name: 'received_at', type: 'timestamptz' })
  receivedAt!: Date

  @Column({ name: 'event_name', type: 'varchar', length: 120, nullable: true })
  eventName?: string

  @Column({ name: 'event_time', type: 'timestamptz', nullable: true })
  eventTime?: Date

  @Column({ name: 'event_region', type: 'varchar', length: 80, nullable: true })
  eventRegion?: string

  @Column({ name: 'event_sequencer', type: 'varchar', length: 255, nullable: true })
  eventSequencer?: string

  @Column({ name: 'failure_reason', type: 'text', nullable: true })
  failureReason?: string

  @CreateDateColumn({ name: 'created_at' })
  createdAt!: Date

  @UpdateDateColumn({ name: 'updated_at' })
  updatedAt!: Date

  @OneToMany(() => OrderIntakeStatusTransitionOrmEntity, (transition) => transition.run)
  transitions!: OrderIntakeStatusTransitionOrmEntity[]

  @OneToMany(() => OrderIntakeValidationErrorOrmEntity, (error) => error.run)
  validationErrors!: OrderIntakeValidationErrorOrmEntity[]
}
