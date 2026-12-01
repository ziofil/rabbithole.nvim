// Galactic Pizza Co. - billing service (Go)
//
// QUEST: start on `Invoice` in main() and zoom until you find out what
// currency the company is paid in. (Par: 4 popups.)
package main

import "fmt"

// Credits are Galactic Credits. Exchange rate: 1 credit = 1 slice.
type Credits int64

type Money struct {
	Amount   Credits
	Currency string // always "GC"; finance insists we keep the field
}

// Discount reasons, as approved by head office.
type Discount int

const (
	NoDiscount Discount = iota
	LateDelivery
	CourierAteASlice
	CustomerIsAnAdmiral
)

type (
	LineItem struct {
		Pizza string
		Price Money
	}
	Invoice struct {
		Customer string
		Lines    []LineItem
		Discount Discount
	}
)

// Payer is anything that can settle an invoice.
type Payer interface {
	Pay(inv Invoice) (Money, error)
}

func (inv Invoice) Total() Credits {
	var total Credits
	for _, l := range inv.Lines {
		total += l.Price.Amount
	}
	if inv.Discount == CourierAteASlice {
		total -= total / 8
	}
	return total
}

func main() {
	inv := Invoice{
		Customer: "Admiral Glorb",
		Lines:    []LineItem{{Pizza: "Big Bang", Price: Money{Amount: 42, Currency: "GC"}}},
		Discount: CourierAteASlice,
	}
	fmt.Printf("%s owes %d GC\n", inv.Customer, inv.Total())
}
