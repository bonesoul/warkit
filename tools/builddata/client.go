package main

import (
	"errors"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// What the client tables say beyond an item's own facts: which items form a
// set, and which vendor sells which item. Both are used to find rewards that
// AllTheThings does not list, and to check the ones it does.

var errNoRanks = errors.New("RenownRewards: no \"Rank N Rewards\" rows; the table layout may have changed")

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

// rankTable is the PvP rank each kind of reward needs, from the client's
// RenownRewards table.
type rankTable struct {
	Seal     map[int]int // slot the seal upgrades -> rank
	Slot     map[int]int // inventory type of an honor vendor item -> rank
	Tabards  []int       // ranks of the tabards, lowest first
	Standard int
	Mount    int
	Weapon   int
}

var rankRewardRe = regexp.MustCompile(`^Rank (\d+) Rewards$`)

// clientRanks reads what each PvP rank unlocks. The table holds the rewards
// of every reward track; the ranks are the rows named "Rank N Rewards". The
// second result lists the rewards no word of rewardKinds stands for.
func clientRanks(build string) (*rankTable, []string, error) {
	rows, err := table(build, "RenownRewards")
	if err != nil {
		return nil, nil, err
	}
	ranks := &rankTable{Seal: map[int]int{}, Slot: map[int]int{}}
	var unknown []string
	found := 0
	for _, r := range rows {
		m := rankRewardRe.FindStringSubmatch(strings.TrimSpace(r["Name_lang"]))
		if m == nil {
			continue
		}
		rank, _ := strconv.Atoi(m[1])
		what := r["Description_lang"]
		found++
		kind, inv := "", 0
		for _, k := range rewardKinds {
			if strings.Contains(what, k.Word) {
				kind, inv = k.Kind, k.Inv
				break
			}
		}
		switch kind {
		case "seal":
			ranks.Seal[inv] = rank
		case "slot":
			ranks.Slot[inv] = rank
		case "tabard":
			ranks.Tabards = append(ranks.Tabards, rank)
		case "standard":
			ranks.Standard = rank
		case "mount":
			ranks.Mount = rank
		case "weapon":
			ranks.Weapon = rank
		case "none":
		default:
			unknown = append(unknown, "rank "+m[1]+": "+what)
		}
	}
	if found == 0 {
		return nil, nil, errNoRanks
	}
	sort.Ints(ranks.Tabards)
	return ranks, unknown, nil
}

// clientFactionSides reads the Faction table: the side of each reputation
// faction, from the parent faction it belongs to.
func clientFactionSides(build string) (map[int]string, error) {
	rows, err := table(build, "Faction")
	if err != nil {
		return nil, err
	}
	out := map[int]string{}
	for _, r := range rows {
		if side := sideFactions[r.num("ParentFactionID")]; side != "" {
			out[r.num("ID")] = side
		}
	}
	if len(out) == 0 {
		return nil, errors.New("Faction: no faction under Alliance Forces or Horde Forces; the table layout may have changed")
	}
	return out, nil
}
