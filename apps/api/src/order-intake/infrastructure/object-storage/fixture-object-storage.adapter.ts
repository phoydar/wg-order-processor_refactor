import { Injectable } from '@nestjs/common'
import {
  ObjectStoragePort,
  ObjectStorageRef
} from '../../../shared/ports/object-storage.port'

@Injectable()
export class FixtureObjectStorageAdapter implements ObjectStoragePort {
  private readonly objects = new Map<string, string>()

  async readText(ref: ObjectStorageRef): Promise<string> {
    const key = this.toObjectKey(ref)
    const object = this.objects.get(key)
    if (object === undefined) {
      throw new Error(`Object not found: ${ref.bucket}/${ref.key}`)
    }

    return object
  }

  putText(ref: ObjectStorageRef, text: string): void {
    this.objects.set(this.toObjectKey(ref), text)
  }

  reset(): void {
    this.objects.clear()
  }

  private toObjectKey(ref: ObjectStorageRef): string {
    return `${ref.bucket}/${ref.key}`
  }
}
