import { OrderIntakeRunOrmEntity } from './order-intake-run.orm-entity'
import { OrderIntakeSourceOrmEntity } from './order-intake-source.orm-entity'
import { OrderIntakeStatusTransitionOrmEntity } from './order-intake-status-transition.orm-entity'
import { OrderIntakeValidationErrorOrmEntity } from './order-intake-validation-error.orm-entity'

export const ORDER_INTAKE_ENTITIES = [
  OrderIntakeSourceOrmEntity,
  OrderIntakeRunOrmEntity,
  OrderIntakeStatusTransitionOrmEntity,
  OrderIntakeValidationErrorOrmEntity
]
