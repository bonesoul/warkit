package main

// Which vendor sells an item, and to which side, as far as the client tables
// say. The tables hold no vendor price list, but three things in them bear on
// the question: the reputation an item needs (its faction belongs to a side),
// the races an item allows, and the vendor lists of the appearance collection
// (clientStock), which name every vendor of an item that has an appearance.

// tableFacts is what the client tables say about where items are sold.
type tableFacts struct {
	Side    map[int]string // item -> "H", "A" or "" (both); absent: the tables do not say
	How     map[int]string // item -> the rule that gave its side
	Vendors map[int][]int  // item -> the named vendors of pvpVendors that sell it, in list order
}

// tableSides works out side and vendor for the honor and battleground vendor
// items of the data. factionSide is clientFactionSides, stock is clientStock,
// sets is clientSets.
func tableSides(items map[int]*item, factionSide map[int]string, stock map[int]map[int]bool, sets [][]int) *tableFacts {
	out := &tableFacts{Side: map[int]string{}, How: map[int]string{}, Vendors: map[int][]int{}}
	wanted := func(id int) bool {
		it := items[id]
		return it != nil && (it.Source == "honor" || it.Source == "rep")
	}
	set := func(id int, side, how string) {
		if _, done := out.Side[id]; !done {
			out.Side[id], out.How[id] = side, how
		}
	}

	// 1. The item itself: the faction it needs standing with, or its races.
	for _, id := range sortedItems(items) {
		it := items[id]
		if !wanted(id) {
			continue
		}
		if side := factionSide[it.NeedFaction]; side != "" {
			set(id, side, "faction")
			continue
		}
		human, orc := it.Races&raceHuman != 0, it.Races&raceOrc != 0
		if it.Races != 0 && human != orc {
			if human {
				set(id, "A", "races")
			} else {
				set(id, "H", "races")
			}
		}
	}

	// 2. The listed vendors that sell it: one side's vendors, or both sides'.
	listed := map[int]int{} // vendor -> index in pvpVendors
	for i, v := range pvpVendors {
		listed[v.ID] = i
	}
	sellers := map[int][]int{} // item -> every vendor of the client's tables
	for _, npc := range sortedInts(stock) {
		for id := range stock[npc] {
			if wanted(id) {
				sellers[id] = append(sellers[id], npc)
			}
		}
	}
	sidesOf := func(id int, vendorSide map[int]string) (string, bool) {
		seen := map[string]bool{}
		for _, npc := range sellers[id] {
			if side := vendorSide[npc]; side != "" {
				seen[side] = true
			}
		}
		switch {
		case seen["H"] && seen["A"]:
			return "", true
		case seen["H"]:
			return "H", true
		case seen["A"]:
			return "A", true
		}
		return "", false
	}
	vendorSide := map[int]string{}
	for _, v := range pvpVendors {
		vendorSide[v.ID] = v.Side
	}
	for _, id := range sortedInts(sellers) {
		if side, ok := sidesOf(id, vendorSide); ok {
			if side == "" && out.Side[id] != "" {
				// Sold by both sides' vendors: that outweighs the item's own faction.
				out.Side[id], out.How[id] = "", "vendors"
			}
			set(id, side, "vendors")
		}
	}

	// 3. A vendor that is not listed, all of whose items of a known side are of
	// one side, is that side's vendor: its other items are that side's too.
	guessed := map[int]string{}
	for _, npc := range sortedInts(stock) {
		if _, ok := listed[npc]; ok {
			continue
		}
		count := map[string]int{}
		for id := range stock[npc] {
			if side, ok := out.Side[id]; ok && side != "" {
				count[side]++
			}
		}
		switch {
		case count["H"] >= minSameSide && count["A"] == 0:
			guessed[npc] = "H"
		case count["A"] >= minSameSide && count["H"] == 0:
			guessed[npc] = "A"
		}
	}
	for _, id := range sortedInts(sellers) {
		if _, done := out.Side[id]; done {
			continue
		}
		if side, ok := sidesOf(id, guessed); ok {
			set(id, side, "unnamed vendor")
		}
	}

	// 4. A set is one side's: its members take the side of those already known.
	for _, members := range sets {
		seen := map[string]bool{}
		for _, id := range members {
			if side, ok := out.Side[id]; ok {
				seen[side] = true
			}
		}
		if len(seen) != 1 {
			continue
		}
		for side := range seen {
			for _, id := range members {
				if wanted(id) {
					set(id, side, "set")
				}
			}
		}
	}

	// The vendor an item names: a listed vendor that sells it, or failing that
	// the supply officer of the faction it needs standing with.
	for _, id := range sortedItems(items) {
		if !wanted(id) {
			continue
		}
		it := items[id]
		var found []int
		for _, v := range pvpVendors {
			if v.Kind != "hall" && v.Kind != "other" && stock[v.ID][id] {
				found = append(found, v.ID)
			}
		}
		if len(found) == 0 && it.NeedFaction != 0 {
			for _, v := range pvpVendors {
				if v.Kind == "bg" && bgFactions[v.BG][v.Side] == it.NeedFaction {
					found = append(found, v.ID)
					break
				}
			}
		}
		if len(found) > 0 {
			out.Vendors[id] = found
		}
	}
	return out
}

// minSameSide is how many items of one side, and none of the other, make an
// unlisted vendor that side's.
const minSameSide = 5
