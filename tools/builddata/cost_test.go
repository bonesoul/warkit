package main

import "testing"

func TestHonorRow(t *testing.T) {
	for _, c := range []struct {
		name  string
		row   row
		price string
		honor bool
	}{
		{"honor and marks", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "ItemID_0": "274895", "ItemCount_0": "10"}, "7500,DI=10", true},
		{"honor alone", row{"CurrencyID_1": "1792", "CurrencyCount_1": "2650"}, "2650", true},
		{"no honor", row{"ItemID_0": "274895", "ItemCount_0": "10"}, "", false},
		{"honor twice", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "CurrencyID_1": "1792", "CurrencyCount_1": "7500"}, "", true},
		{"a mark twice", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "ItemID_0": "20560", "ItemCount_0": "10", "ItemID_1": "20560", "ItemCount_1": "5"}, "", true},
		{"also gold", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "Money": "100"}, "", true},
		{"also another item", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "ItemID_0": "19024", "ItemCount_0": "1"}, "", true},
		{"also another currency", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "CurrencyID_1": "390", "CurrencyCount_1": "5"}, "", true},
		{"also a standing", row{"CurrencyID_0": "1792", "CurrencyCount_0": "7500", "MinFactionID": "729", "MinReputation": "5"}, "", true},
	} {
		price, honor := honorRow(c.row)
		if price != c.price || honor != c.honor {
			t.Errorf("%s: got %q, %v; want %q, %v", c.name, price, honor, c.price, c.honor)
		}
	}
}

// The cost rows of rules.go must be prices the price rule can give: a row
// written down wrongly would stop every run.
func TestHonorCostRowsAreRulePrices(t *testing.T) {
	rule := map[string]bool{}
	for _, p := range honorPrices {
		c := &cost{Honor: p.Honor}
		if p.Marks != 0 {
			c.Marks = map[string]int{p.BG: p.Marks}
		}
		rule[c.key()] = true
	}
	for _, honor := range sealPrices {
		rule[(&cost{Honor: honor}).key()] = true
	}
	for id, price := range honorCostRows {
		if !rule[price] {
			t.Errorf("cost row %d: no price rule gives %s", id, price)
		}
	}
}
