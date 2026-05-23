import { Type } from 'class-transformer'
import {
  IsISO8601,
  IsNumber,
  IsOptional,
  IsString,
  ValidateNested
} from 'class-validator'

export class S3OrderIntakeEventDto {
  @IsString()
  name!: string

  @IsISO8601()
  time!: string

  @IsString()
  region!: string

  @IsOptional()
  @IsString()
  sequencer?: string
}

export class S3OrderIntakeSourceDto {
  @IsString()
  bucket!: string

  @IsString()
  key!: string

  @IsString()
  eTag!: string

  @IsOptional()
  @IsNumber()
  size?: number
}

export class S3OrderIntakeCopyDto {
  @IsString()
  bucket!: string

  @IsString()
  key!: string
}

export class S3OrderIntakeFileDto {
  @IsString()
  name!: string

  @IsOptional()
  @IsString()
  contentType?: string

  @IsOptional()
  @IsNumber()
  contentLength?: number
}

export class S3OrderIntakeDto {
  @IsISO8601()
  receivedAt!: string

  @ValidateNested()
  @Type(() => S3OrderIntakeEventDto)
  event!: S3OrderIntakeEventDto

  @ValidateNested()
  @Type(() => S3OrderIntakeSourceDto)
  source!: S3OrderIntakeSourceDto

  @ValidateNested()
  @Type(() => S3OrderIntakeCopyDto)
  copy!: S3OrderIntakeCopyDto

  @ValidateNested()
  @Type(() => S3OrderIntakeFileDto)
  file!: S3OrderIntakeFileDto
}
