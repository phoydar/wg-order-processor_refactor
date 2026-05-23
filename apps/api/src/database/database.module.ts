import { Module } from '@nestjs/common'
import { TypeOrmModule } from '@nestjs/typeorm'
import { getTypeOrmOptions, shouldUseTypeOrmPersistence } from './typeorm-options'

@Module({
  imports: shouldUseTypeOrmPersistence() ? [TypeOrmModule.forRoot(getTypeOrmOptions())] : []
})
export class DatabaseModule {}
