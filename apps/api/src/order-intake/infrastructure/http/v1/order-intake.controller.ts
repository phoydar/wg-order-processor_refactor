import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  UseGuards,
  Version
} from '@nestjs/common'
import { RecordS3IntakeUseCase } from '../../../application/use-cases/record-s3-intake.use-case'
import { GetOrderIntakeRunUseCase } from '../../../application/use-cases/get-order-intake-run.use-case'
import { ReplayOrderIntakeRunUseCase } from '../../../application/use-cases/replay-order-intake-run.use-case'
import { S3OrderIntakeDto } from './dto/s3-order-intake.dto'
import { OrderIntakeSignatureGuard } from './guards/order-intake-signature.guard'
import { OperatorRoleGuard } from './guards/operator-role.guard'

@Controller('order-intake')
export class OrderIntakeController {
  constructor(
    private readonly recordS3Intake: RecordS3IntakeUseCase,
    private readonly getRun: GetOrderIntakeRunUseCase,
    private readonly replayRun: ReplayOrderIntakeRunUseCase
  ) {}

  @Post('s3')
  @Version('1')
  @HttpCode(HttpStatus.ACCEPTED)
  @UseGuards(OrderIntakeSignatureGuard)
  async recordS3(@Body() body: S3OrderIntakeDto) {
    return this.recordS3Intake.execute({
      receivedAt: new Date(body.receivedAt),
      event: {
        name: body.event.name,
        time: new Date(body.event.time),
        region: body.event.region,
        sequencer: body.event.sequencer
      },
      source: body.source,
      copy: body.copy,
      file: body.file
    })
  }

  @Get('runs/:runId')
  @Version('1')
  @UseGuards(OperatorRoleGuard)
  async getRunDetails(@Param('runId') runId: string) {
    return this.getRun.execute(runId)
  }

  @Post('runs/:runId/replay')
  @Version('1')
  @HttpCode(HttpStatus.ACCEPTED)
  @UseGuards(OperatorRoleGuard)
  async replay(@Param('runId') runId: string) {
    return this.replayRun.execute(runId)
  }
}
