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

// A listed row that is deleted is one thing, a listed row that is still there
// and no longer asks for honor another: the first is reported, the second
// stops the run.
func TestCostRowChanges(t *testing.T) {
	known := map[int]string{1: "7500,DI=10", 2: "7500,DI=10", 3: "2650", 4: "9000,AV=15", 5: "1200"}
	honor := func(id, amount string, more ...string) row {
		r := row{"ID": id, "CurrencyID_0": "1792", "CurrencyCount_0": amount}
		for i := 0; i+1 < len(more); i += 2 {
			r[more[i]] = more[i+1]
		}
		return r
	}
	rows := []row{
		honor("1", "7500", "ItemID_0", "274895", "ItemCount_0", "10"), // the same
		{"ID": "2", "ItemID_0": "274895", "ItemCount_0": "10"},        // marks only now
		honor("3", "2650", "Money", "100"),                            // more than honor
		honor("4", "12000", "ItemID_0", "20560", "ItemCount_0", "15"), // another price
		honor("9", "8100"), // not listed
		{"ID": "10", "ItemID_0": "19024", "ItemCount_0": "1"}, // not listed, no honor: nothing to say
	}
	want := []rowChange{
		{1, rowSame, "7500,DI=10", "7500,DI=10"},
		{2, rowNoHonor, "7500,DI=10", ""},
		{3, rowOther, "2650", ""},
		{4, rowChanged, "9000,AV=15", "12000,AV=15"},
		{5, rowGone, "1200", ""},
		{9, rowNew, "", "8100"},
	}
	got := costRowChanges(known, rows)
	if len(got) != len(want) {
		t.Fatalf("got %d changes, want %d: %v", len(got), len(want), got)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("change %d: got %v, want %v", i, got[i], want[i])
		}
	}
}

func TestOldItems(t *testing.T) {
	text := "WarkitData = {\n" +
		"  build = \"1.60.1.71346\",\n" +
		"  marks = { WSG = 20558, DI = 274895 },\n" +
		"  items = {\n" +
		"    [274444] = { name = \"Greater Insignia of the Horde\", q = 3, src = \"honor\", honor = 5250, gold = 15000, rank = 2, npc = 12793 },\n" +
		// Two spaces, a name that looks like fields, two kinds of mark.
		"  [274969] = { name = \"A \\\"quoted\\\" name, honor = 1 }\", classes = { \"HUNTER\" }, src = \"honor\", honor = 7500, marks = { DI = 10, WSG = 5 }, npc = 12781 },\n" +
		"    [272531] = { name = \"Helmet\", src = \"upgrade\", from = 272491, seal = 275241, rank = 13 },\n" +
		// No blanks around the equals signs.
		"    [18241]={name=\"Bridle\",src=\"honor\",gold=1000000,marks={AV=3}},\n" +
		"    -- a comment\n" +
		"  },\n" +
		"  vendors = {\n" +
		"    [12793] = { name = \"Brave Stonehide\", side = \"H\" },\n" +
		"  },\n" +
		"}\n"
	items, unread, whole := oldItems(text)
	if len(items) != 4 || len(unread) != 0 || !whole {
		t.Fatalf("read %d items with %d unread, whole %v; want 4, 0 and true: %v", len(items), len(unread), whole, unread)
	}
	for id, want := range map[int]string{
		274444: "15000 copper + 5250 honor",
		274969: "7500 honor + 10 DI marks + 5 WSG marks",
		272531: "item 272491 + seal 275241",
		18241:  "1000000 copper + 3 AV marks",
	} {
		if got := items[id].payment(); got != want {
			t.Errorf("item %d: got %q, want %q", id, got, want)
		}
	}
	// A second kind of mark that goes is a loss, though marks remain.
	now := &oldItem{Source: "honor", Honor: 7500, Marks: map[string]int{"DI": 10}}
	if lost := items[274969].lostTo(now); len(lost) != 1 || lost[0] != "its 5 WSG marks" {
		t.Errorf("lost %v, want the WSG marks", lost)
	}
	// An amount that changes is not a loss.
	now = &oldItem{Source: "honor", Honor: 8000, Marks: map[string]int{"DI": 10, "WSG": 5}}
	if lost := items[274969].lostTo(now); len(lost) != 0 {
		t.Errorf("lost %v, want nothing: only an amount changed", lost)
	}
}

// A line of the items table that cannot be read whole is named, never passed
// over: its price would count as absent, and a lost price as no loss.
func TestOldItemsUnread(t *testing.T) {
	for name, line := range map[string]string{
		"a price that is no number": `    [5] = { name = "x", src = "honor", honor = lots },`,
		"a mark that is no number":  `    [5] = { name = "x", src = "honor", marks = { AV = some } },`,
		"marks that are no table":   `    [5] = { name = "x", src = "honor", marks = 3 },`,
		"no source":                 `    [5] = { name = "x", honor = 5 },`,
		"a field twice":             `    [5] = { name = "x", src = "honor", gold = 1, gold = 2 },`,
		"an entry on two lines":     `    [5] = { name = "x", src = "honor",`,
		"a string left open":        `    [5] = { name = "x, src = "honor" },`,
		"something else":            `    local x = 5`,
	} {
		items, unread, whole := oldItems("WarkitData = {\n  items = {\n" + line + "\n  },\n}\n")
		if len(items) != 0 || len(unread) != 1 || !whole {
			t.Errorf("%s: read %d items with %d unread, whole %v; want 0, 1 and true", name, len(items), len(unread), whole)
		}
	}
	// The same item twice: the second is not read over the first.
	twice := "items = {\n[5] = { name = \"x\", src = \"honor\", gold = 1 },\n[5] = { name = \"x\", src = \"honor\" },\n},\n"
	if items, unread, _ := oldItems(twice); len(items) != 1 || len(unread) != 1 {
		t.Errorf("an item twice: read %d items with %d unread, want 1 and 1", len(items), len(unread))
	}
	// A file with no items table has no items, and nothing unread.
	if items, unread, _ := oldItems("x = { [5] = { src = \"honor\", honor = 5 } }"); len(items) != 0 || len(unread) != 0 {
		t.Errorf("no items table: read %d items with %d unread, want 0 and 0", len(items), len(unread))
	}
}

// A file that stops between two items, or whose items table runs into the
// next table, is cut off: the items it still has are not the whole of it.
func TestOldItemsCutOff(t *testing.T) {
	item := "    [5] = { name = \"x\", src = \"honor\", gold = 1 },\n"
	for name, c := range map[string]struct {
		text  string
		whole bool
	}{
		"a whole file":            {"WarkitData = {\n  items = {\n" + item + "  },\n  vendors = {\n  },\n}\n", true},
		"the file ends after one": {"WarkitData = {\n  items = {\n" + item, false},
		"another table starts":    {"WarkitData = {\n  items = {\n" + item + "  vendors = {\n  },\n}\n", false},
		"nothing after the brace": {"WarkitData = {\n  items = {\n", false},
	} {
		items, unread, whole := oldItems(c.text)
		if whole != c.whole || len(unread) != 0 || (len(items) != 1 && name != "nothing after the brace") {
			t.Errorf("%s: read %d items with %d unread, whole %v; want whole %v", name, len(items), len(unread), whole, c.whole)
		}
	}
}
