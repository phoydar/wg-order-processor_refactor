export interface SourceObjectIdentityProps {
  bucket: string
  key: string
  eTag: string
}

export class SourceObjectIdentity {
  private constructor(
    readonly bucket: string,
    readonly key: string,
    readonly eTag: string
  ) {}

  static create(props: SourceObjectIdentityProps): SourceObjectIdentity {
    if (!props.bucket.trim()) {
      throw new Error('source.bucket is required')
    }
    if (!props.key.trim()) {
      throw new Error('source.key is required')
    }
    if (!props.eTag.trim()) {
      throw new Error('source.eTag is required')
    }

    return new SourceObjectIdentity(props.bucket, props.key, props.eTag)
  }

  toKey(): string {
    return `${this.bucket}:${this.key}:${this.eTag}`
  }
}
