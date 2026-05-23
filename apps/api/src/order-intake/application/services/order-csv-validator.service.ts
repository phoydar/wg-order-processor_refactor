import { Inject, Injectable } from '@nestjs/common'
import { parse } from 'csv-parse/sync'
import {
  ORDER_REFERENCE_DATA_PORT,
  OrderReferenceDataPort
} from '../ports/order-reference-data.port'
import { OrderIntakeValidationError } from '../../domain/validation-error'

const REQUIRED_COLUMNS = [
  'SalesOrderNumber',
  'CustomerCode',
  'SKU',
  'Quantity',
  'ShipToName',
  'ShipToAddress1',
  'ShipToCity',
  'ShipToState',
  'ShipToZip',
  'ShipVia',
  'RequestedShipDate',
  'PosterCheckEnabled'
]

type CsvRow = Record<string, string | undefined>

@Injectable()
export class OrderCsvValidatorService {
  constructor(
    @Inject(ORDER_REFERENCE_DATA_PORT)
    private readonly referenceData: OrderReferenceDataPort
  ) {}

  async validate(csvText: string): Promise<OrderIntakeValidationError[]> {
    const errors: OrderIntakeValidationError[] = []
    let rows: CsvRow[]

    try {
      rows = parse(csvText, {
        bom: true,
        columns: true,
        skip_empty_lines: true,
        trim: true
      }) as CsvRow[]
    } catch (error) {
      return [
        {
          row: 0,
          column: 'file',
          code: 'csv_parse_failed',
          message: error instanceof Error ? error.message : 'CSV parse failed'
        }
      ]
    }

    const headerRow = rows.length > 0 ? Object.keys(rows[0]) : []
    for (const column of REQUIRED_COLUMNS) {
      if (!headerRow.includes(column)) {
        errors.push({
          row: 1,
          column,
          code: 'missing_required_column',
          message: `Missing required column: ${column}`
        })
      }
    }

    if (errors.length > 0) {
      return errors
    }

    for (const [index, row] of rows.entries()) {
      const rowNumber = index + 2
      this.validateRequiredValues(row, rowNumber, errors)
      await this.validateReferenceValues(row, rowNumber, errors)
    }

    return errors
  }

  private validateRequiredValues(
    row: CsvRow,
    rowNumber: number,
    errors: OrderIntakeValidationError[]
  ): void {
    for (const column of REQUIRED_COLUMNS) {
      if (!row[column]) {
        errors.push({
          row: rowNumber,
          column,
          code: 'missing_required_value',
          message: `Missing required value for ${column}`
        })
      }
    }

    const quantity = Number(row.Quantity)
    if (!Number.isInteger(quantity) || quantity <= 0) {
      errors.push({
        row: rowNumber,
        column: 'Quantity',
        code: 'invalid_quantity',
        message: 'Quantity must be a positive integer'
      })
    }
  }

  private async validateReferenceValues(
    row: CsvRow,
    rowNumber: number,
    errors: OrderIntakeValidationError[]
  ): Promise<void> {
    const sku = row.SKU
    if (sku && !(await this.referenceData.skuExists(sku))) {
      errors.push({
        row: rowNumber,
        column: 'SKU',
        code: 'unknown_sku',
        message: `Unknown SKU: ${sku}`
      })
    }

    const customerCode = row.CustomerCode
    if (customerCode && !(await this.referenceData.customerExists(customerCode))) {
      errors.push({
        row: rowNumber,
        column: 'CustomerCode',
        code: 'unknown_customer',
        message: `Unknown customer: ${customerCode}`
      })
    }

    const shipVia = row.ShipVia
    if (shipVia && !(await this.referenceData.shipMethodAllowed(shipVia))) {
      errors.push({
        row: rowNumber,
        column: 'ShipVia',
        code: 'unknown_ship_method',
        message: `Unknown ship method: ${shipVia}`
      })
    }
  }
}
