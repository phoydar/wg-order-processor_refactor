import { GetObjectCommand, S3Client } from '@aws-sdk/client-s3'
import { Injectable } from '@nestjs/common'
import { Readable } from 'node:stream'
import { getS3ClientConfig } from '../../../shared/config/object-storage-options'
import {
  ObjectStoragePort,
  ObjectStorageRef
} from '../../../shared/ports/object-storage.port'

type S3Body = string | Uint8Array | Readable | { transformToString(): Promise<string> }

@Injectable()
export class S3ObjectStorageAdapter implements ObjectStoragePort {
  private readonly client: S3Client

  constructor() {
    this.client = new S3Client(getS3ClientConfig())
  }

  async readText(ref: ObjectStorageRef): Promise<string> {
    const response = await this.client.send(
      new GetObjectCommand({
        Bucket: ref.bucket,
        Key: ref.key
      })
    )

    if (!response.Body) {
      throw new Error(`S3 object had no body: ${ref.bucket}/${ref.key}`)
    }

    return this.bodyToString(response.Body as S3Body)
  }

  private async bodyToString(body: S3Body): Promise<string> {
    if (typeof body === 'string') {
      return body
    }

    if (body instanceof Uint8Array) {
      return Buffer.from(body).toString('utf8')
    }

    if (this.hasTransformToString(body)) {
      return body.transformToString()
    }

    if (body instanceof Readable) {
      const chunks: Buffer[] = []
      for await (const chunk of body) {
        chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(String(chunk)))
      }

      return Buffer.concat(chunks).toString('utf8')
    }

    throw new Error('Unsupported S3 object body type')
  }

  private hasTransformToString(body: S3Body): body is { transformToString(): Promise<string> } {
    return (
      typeof body === 'object' &&
      body !== null &&
      'transformToString' in body &&
      typeof body.transformToString === 'function'
    )
  }
}
