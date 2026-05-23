import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Injectable
} from '@nestjs/common'
import { Request } from 'express'

@Injectable()
export class OperatorRoleGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest<Request>()
    const role = request.headers['x-wg-operator-role']
    const normalizedRole = Array.isArray(role) ? role[0] : role

    if (normalizedRole === 'ops' || normalizedRole === 'admin') {
      return true
    }

    throw new ForbiddenException('Ops or admin role is required')
  }
}
