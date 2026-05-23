import { INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import { createHmac, randomUUID } from 'node:crypto'
import { AppModule } from '../src/app.module'
import { OBJECT_STORAGE_PORT } from '../src/shared/ports/object-storage.port'
import { FixtureObjectStorageAdapter } from '../src/order-intake/infrastructure/object-storage/fixture-object-storage.adapter'
import { OrderIntakeController } from '../src/order-intake/infrastructure/http/v1/order-intake.controller'
import { OrderIntakeSignatureGuard } from '../src/order-intake/infrastructure/http/v1/guards/order-intake-signature.guard'

const validCsv = [
  'SalesOrderNumber,CustomerCode,SKU,Quantity,ShipToName,ShipToAddress1,ShipToCity,ShipToState,ShipToZip,ShipVia,RequestedShipDate,PosterCheckEnabled',
  'SO-1,GOVDOCS,SKU-001,2,Jane Doe,1 Main St,New York,NY,10001,UPS Ground,2026-05-22,false'
].join('\n')

const payload = {
  receivedAt: '2026-05-19T19:20:57.752Z',
  event: {
    name: 'ObjectCreated:Put',
    time: '2026-05-19T19:14:29.614Z',
    region: 'us-east-1',
    sequencer: '006A0CB69593388E68'
  },
  source: {
    bucket: 'print-vendor-data-transfer-shared',
    key: 'wallace/govdocs-uploads/20260519_Daily_Large_WG.csv',
    eTag: '08a476c7f014a3305527487063419863',
    size: 142006
  },
  copy: {
    bucket: 'govdocs-new-orders',
    key: '20260519_Daily_Large_WG.csv'
  },
  file: {
    name: '20260519_Daily_Large_WG.csv',
    contentType: 'text/csv',
    contentLength: 142006
  }
}

function buildUniquePayload() {
  const uniqueId = randomUUID()
  return {
    ...payload,
    source: {
      ...payload.source,
      eTag: uniqueId
    },
    copy: {
      ...payload.copy,
      key: `${uniqueId}.csv`
    },
    file: {
      ...payload.file,
      name: `${uniqueId}.csv`
    }
  }
}

async function waitForValidatedRun(controller: OrderIntakeController, runId: string) {
  for (let attempt = 0; attempt < 20; attempt += 1) {
    const details = await controller.getRunDetails(runId)
    if (details.run.status === 'validated') {
      return details
    }

    await new Promise((resolve) => setTimeout(resolve, 25))
  }

  return controller.getRunDetails(runId)
}

function signedRequest(rawBody: string, secret: string) {
  const timestamp = new Date().toISOString()
  const signature = `sha256=${createHmac('sha256', secret)
    .update(`${timestamp}.${rawBody}`)
    .digest('hex')}`

  return {
    switchToHttp: () => ({
      getRequest: () => ({
        headers: {
          'x-wg-timestamp': timestamp,
          'x-wg-signature': signature
        },
        rawBody: Buffer.from(rawBody),
        body: payload
      })
    })
  }
}

describe('Order intake API boundary', () => {
  let app: INestApplication
  let controller: OrderIntakeController
  let intakePayload: typeof payload

  beforeEach(async () => {
    process.env.ORDER_INTAKE_WEBHOOK_SECRET = 'test-secret'
    intakePayload = buildUniquePayload()

    const moduleRef = await Test.createTestingModule({
      imports: [AppModule]
    }).compile()

    app = moduleRef.createNestApplication()
    const storage = app.get<FixtureObjectStorageAdapter>(OBJECT_STORAGE_PORT)
    storage.putText({ bucket: intakePayload.copy.bucket, key: intakePayload.copy.key }, validCsv)
    controller = app.get(OrderIntakeController)

    await app.init()
  })

  afterEach(async () => {
    await app.close()
    delete process.env.ORDER_INTAKE_WEBHOOK_SECRET
  })

  it('accepts the Lambda payload shape and exposes the processed run resource', async () => {
    const response = await controller.recordS3(intakePayload)

    expect(response).toMatchObject({
      status: 'received',
      reusedExistingRun: false
    })

    const details = await waitForValidatedRun(controller, response.runId)
    expect(details.run.status).toBe('validated')
    expect(details.transitions.map((transition) => transition.toStatus)).toEqual([
      'received',
      'copied',
      'processing',
      'validated'
    ])
  })

  it('validates HMAC signatures over the raw Lambda payload body', () => {
    const guard = new OrderIntakeSignatureGuard()
    const rawBody = JSON.stringify(payload)

    expect(guard.canActivate(signedRequest(rawBody, 'test-secret') as never)).toBe(true)
  })

  it('rejects unsigned Lambda payloads', () => {
    const guard = new OrderIntakeSignatureGuard()

    expect(() =>
      guard.canActivate({
        switchToHttp: () => ({
          getRequest: () => ({
            headers: {},
            rawBody: Buffer.from(JSON.stringify(payload)),
            body: payload
          })
        })
      } as never)
    ).toThrow('Missing order intake signature headers')
  })
})
