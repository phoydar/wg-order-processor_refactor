import {
  Column,
  CreateDateColumn,
  Entity,
  OneToMany,
  PrimaryColumn,
  UpdateDateColumn
} from 'typeorm'
import { OrderIntakeRunOrmEntity } from './order-intake-run.orm-entity'

@Entity({ name: 'order_intake_sources' })
export class OrderIntakeSourceOrmEntity {
  @PrimaryColumn({ type: 'varchar', length: 80 })
  id!: string

  @Column({ name: 'identity_key', type: 'varchar', length: 1024, unique: true })
  identityKey!: string

  @Column({ name: 'source_bucket', type: 'varchar', length: 255 })
  sourceBucket!: string

  @Column({ name: 'source_key', type: 'varchar', length: 1024 })
  sourceKey!: string

  @Column({ name: 'source_etag', type: 'varchar', length: 255 })
  sourceETag!: string

  @Column({ name: 'source_size', type: 'integer', nullable: true })
  sourceSize?: number

  @CreateDateColumn({ name: 'created_at' })
  createdAt!: Date

  @UpdateDateColumn({ name: 'updated_at' })
  updatedAt!: Date

  @OneToMany(() => OrderIntakeRunOrmEntity, (run) => run.source)
  runs!: OrderIntakeRunOrmEntity[]
}
