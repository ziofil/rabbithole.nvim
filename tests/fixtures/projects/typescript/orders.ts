// Galactic Pizza Co. - web ordering frontend (TypeScript)
//
// QUEST: start on `CheckoutProps` in `checkout()` at the bottom and zoom
// until you find out what a customer may write in the delivery notes.
// (Par: 4 popups.)

/** How the customer would like to be addressed. Mandatory. */
export type Honorific = "Captain" | "Admiral" | "Your Cheesiness";

/** Free text, but the courier has a limited vocabulary. */
type DeliveryNote = `please ${"knock" | "hover" | "leave in orbit"}`;

export interface Customer {
  name: string;
  honorific: Honorific;
  planet: string;
  notes?: DeliveryNote;
  referredBy?: Customer; // loyalty scheme: customers bring customers
}

export enum Size {
  Small = 20,
  Large = 40,
  BlackHole = Infinity, // fits everything, returns nothing
}

interface OrderLine {
  pizza: string;
  size: Size;
  quantity: number;
}

type Order = {
  id: `GPC-${number}`;
  customer: Customer;
  lines: OrderLine[];
};

type Draft<T> = { [K in keyof T]?: T[K] };

export type CheckoutProps = Pick<Order, "customer"> & { draft: Draft<Order> };

class PizzaOven {
  bake(order: Order): string {
    return `${order.lines.length} pizzas for ${order.customer.honorific} ${order.customer.name}`;
  }
}

export function checkout(props: CheckoutProps): string {
  const oven = new PizzaOven();
  return oven.bake({ id: "GPC-1", customer: props.customer, lines: [] });
}
