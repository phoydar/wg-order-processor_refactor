import { Injectable } from '@nestjs/common'
import { OrderReferenceDataPort } from '../../application/ports/order-reference-data.port'

@Injectable()
export class FixtureOrderReferenceDataAdapter implements OrderReferenceDataPort {
  private readonly skus = new Set(['SKU-001', 'SKU-002', 'GOVDOCS-LARGE'])
  private readonly customers = new Set(['GOVDOCS', 'WALLACE'])
  private readonly shipMethods = new Set([
    'UPS Ground',
    'UPS Worldwide Expedited',
    'FedEx Ground',
    'USPS Marketing Mail',
    'USPS Ground Advantage'
  ])

  async skuExists(sku: string): Promise<boolean> {
    return this.skus.has(sku)
  }

  async customerExists(customerCode: string): Promise<boolean> {
    return this.customers.has(customerCode)
  }

  async shipMethodAllowed(shipVia: string): Promise<boolean> {
    return this.shipMethods.has(shipVia)
  }
}
