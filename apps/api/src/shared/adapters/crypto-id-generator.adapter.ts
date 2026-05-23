import { Injectable } from '@nestjs/common'
import { randomUUID } from 'node:crypto'
import { IdGeneratorPort } from '../ports/id-generator.port'

@Injectable()
export class CryptoIdGeneratorAdapter implements IdGeneratorPort {
  generate(prefix = 'id'): string {
    return `${prefix}_${randomUUID()}`
  }
}
