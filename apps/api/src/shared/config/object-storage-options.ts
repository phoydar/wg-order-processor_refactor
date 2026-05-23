import { S3ClientConfig } from '@aws-sdk/client-s3'

export type ObjectStorageAdapterKind = 'fixture' | 's3'

export function getObjectStorageAdapterKind(): ObjectStorageAdapterKind {
  const configured = process.env.OBJECT_STORAGE_ADAPTER ?? 'fixture'

  if (configured !== 'fixture' && configured !== 's3') {
    throw new Error('OBJECT_STORAGE_ADAPTER must be either "fixture" or "s3"')
  }

  return configured
}

export function shouldUseS3ObjectStorage(): boolean {
  return getObjectStorageAdapterKind() === 's3'
}

export function getS3ClientConfig(): S3ClientConfig {
  const region = process.env.AWS_REGION ?? process.env.AWS_DEFAULT_REGION
  if (!region) {
    throw new Error('AWS_REGION or AWS_DEFAULT_REGION is required when OBJECT_STORAGE_ADAPTER=s3')
  }

  return {
    region,
    endpoint: process.env.AWS_S3_ENDPOINT,
    forcePathStyle: process.env.AWS_S3_FORCE_PATH_STYLE === 'true'
  }
}
