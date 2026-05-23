export const OBJECT_STORAGE_PORT = Symbol('OBJECT_STORAGE_PORT')

export interface ObjectStorageRef {
  bucket: string
  key: string
}

export interface ObjectStoragePort {
  readText(ref: ObjectStorageRef): Promise<string>
}
