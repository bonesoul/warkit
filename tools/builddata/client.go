package main

import "sort"

// What the client tables say beyond an item's own facts: which items form a
// set, and which vendor sells which item. Both are used to find rewards that
// AllTheThings does not list, and to check the ones it does.

// clientSets returns the members of every item set of the ItemSet table, in
// the table's order.
func clientSets(build string) ([][]int, error) {
	rows, err := table(build, "ItemSet")
	if err != nil {
		return nil, err
	}
	sort.Slice(rows, func(a, b int) bool { return rows[a].num("ID") < rows[b].num("ID") })
	var sets [][]int
	for _, r := range rows {
		var members []int
		for column := range r {
			if len(column) > 7 && column[:7] == "ItemID_" {
				if id := r.num(column); id > 0 {
					members = append(members, id)
				}
			}
		}
		sort.Ints(members)
		if len(members) > 0 {
			sets = append(sets, members)
		}
	}
	return sets, nil
}

// clientStock returns, per vendor, the items the client says it sells. The
// client keeps this for the appearance collection only (the tables
// CollectableSourceVendorSparse, CollectableSourceInfo and
// ItemModifiedAppearance), so an item without an appearance, such as a
// trinket, a ring or a mount, is never in it: the list is a lower bound.
func clientStock(build string) (map[int]map[int]bool, error) {
	sold, err := table(build, "CollectableSourceVendorSparse")
	if err != nil {
		return nil, err
	}
	infos, err := table(build, "CollectableSourceInfo")
	if err != nil {
		return nil, err
	}
	looks, err := table(build, "ItemModifiedAppearance")
	if err != nil {
		return nil, err
	}
	itemOf := map[int]int{} // appearance -> item
	for _, r := range looks {
		itemOf[r.num("ID")] = r.num("ItemID")
	}
	lookOf := map[int]int{} // source -> appearance
	for _, r := range infos {
		lookOf[r.num("ID")] = r.num("ItemModifiedAppearanceID")
	}
	stock := map[int]map[int]bool{}
	for _, r := range sold {
		id := itemOf[lookOf[r.num("CollectableSourceInfoID")]]
		npc := r.num("CreatureID")
		if id == 0 || npc == 0 {
			continue
		}
		if stock[npc] == nil {
			stock[npc] = map[int]bool{}
		}
		stock[npc][id] = true
	}
	return stock, nil
}
