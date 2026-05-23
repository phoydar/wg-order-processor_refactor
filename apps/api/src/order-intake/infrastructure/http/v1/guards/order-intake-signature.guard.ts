import {
  CanActivate,
  ExecutionContext,
  Injectable,
  UnauthorizedException
} from '@nestjs/common'
import { Request } from 'express'
import { createHmac, timingSafeEqual } from 'node:crypto'

interface RawBodyRequest extends Request {
  rawBody?: Buffer
}

const SIGNATURE_HEADER = 'x-wg-signature'
const TIMESTAMP_HEADER = 'x-wg-timestamp'
const MAX_SKEW_MS = 5 * 60 * 1000

@Injectable()
export class OrderIntakeSignatureGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest<RawBodyRequest>()
    const secret = process.env.ORDER_INTAKE_WEBHOOK_SECRET

    if (!secret) {
      throw new UnauthorizedException('Order intake webhook secret is not configured')
    }

    const timestamp = this.getHeader(request, TIMESTAMP_HEADER)
    const signature = this.getHeader(request, SIGNATURE_HEADER)
    if (!timestamp || !signature) {
      throw new UnauthorizedException('Missing order intake signature headers')
    }

    const timestampMs = Date.parse(timestamp)
    if (!Number.isFinite(timestampMs) || Math.abs(Date.now() - timestampMs) > MAX_SKEW_MS) {
      throw new UnauthorizedException('Order intake signature timestamp is outside tolerance')
    }

    const rawBody = request.rawBody?.toString('utf8') ?? JSON.stringify(request.body)
    const expected = `sha256=${createHmac('sha256', secret)
      .update(`${timestamp}.${rawBody}`)
      .digest('hex')}`

    if (!this.safeEqual(signature, expected)) {
      throw new UnauthorizedException('Invalid order intake signature')
    }

    return true
  }

  private getHeader(request: Request, name: string): string | undefined {
    const value = request.headers[name]
    return Array.isArray(value) ? value[0] : value
  }

  private safeEqual(actual: string, expected: string): boolean {
    const actualBuffer = Buffer.from(actual)
    const expectedBuffer = Buffer.from(expected)
    if (actualBuffer.length !== expectedBuffer.length) {
      return false
    }

    return timingSafeEqual(actualBuffer, expectedBuffer)
  }
}
