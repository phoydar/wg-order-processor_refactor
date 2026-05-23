export const ORDER_REFERENCE_DATA_PORT = Symbol('ORDER_REFERENCE_DATA_PORT')

export interface OrderReferenceDataPort {
  skuExists(sku: string): Promise<boolean>
  customerExists(customerCode: string): Promise<boolean>
  shipMethodAllowed(shipVia: string): Promise<boolean>
}
