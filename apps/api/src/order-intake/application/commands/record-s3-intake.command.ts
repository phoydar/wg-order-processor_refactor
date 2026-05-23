export interface RecordS3IntakeCommand {
  receivedAt: Date
  event: {
    name: string
    time: Date
    region: string
    sequencer?: string
  }
  source: {
    bucket: string
    key: string
    eTag: string
    size?: number
  }
  copy: {
    bucket: string
    key: string
  }
  file: {
    name: string
    contentType?: string
    contentLength?: number
  }
}
