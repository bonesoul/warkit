package main

import (
	"errors"
	"math"
	"regexp"
	"slices"
	"sort"
	"strconv"
	"strings"
)

// What the client tables say beyond an item's own facts: which items form a
// set, and which vendor sells which item. Both are used to find rewards that
// AllTheThings does not list, and to check the ones it does.

var errNoRanks = errors.New("RenownRewards: no \"Rank N Rewards\" rows; the table layout may have changed")

// clientSets returns the members of every item set of the ItemSet table, in
// the table's order, and the name of each.
func clientSets(build string) ([][]int, []string, error) {
	rows, err := table(build, "ItemSet")
	if err != nil {
		return nil, nil, err
	}
	sort.Slice(rows, func(a, b int) bool { return rows[a].num("ID") < rows[b].num("ID") })
	var sets [][]int
	var names []string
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
			names = append(names, r["Name_lang"])
		}
	}
	return sets, names, nil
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

// clientSourced returns the items the appearance collection names any source
// for (a vendor, a quest, an encounter).
func clientSourced(build string) (map[int]bool, error) {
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
	out := map[int]bool{}
	for _, r := range infos {
		if id := itemOf[r.num("ItemModifiedAppearanceID")]; id != 0 {
			out[id] = true
		}
	}
	return out, nil
}

// clientSpellAreas returns the battleground an item's spell is tied to: the
// spell an item casts when used (ItemXItemEffect, ItemEffect) can require an
// area (SpellCastingRequirements, AreaGroupMember), and a few such areas are
// a battleground (bgAreas). An item is in the result only when every area
// requirement of its spells is one single battleground: a spell allowed in a
// list of areas says nothing, even when the battlegrounds are among them, and
// so do spells that require different areas.
func clientSpellAreas(build string) (map[int]string, error) {
	uses, err := table(build, "ItemXItemEffect")
	if err != nil {
		return nil, err
	}
	effects, err := table(build, "ItemEffect")
	if err != nil {
		return nil, err
	}
	needs, err := table(build, "SpellCastingRequirements")
	if err != nil {
		return nil, err
	}
	members, err := table(build, "AreaGroupMember")
	if err != nil {
		return nil, err
	}
	areas := map[int][]int{} // area group -> its areas
	for _, r := range members {
		areas[r.num("AreaGroupID")] = append(areas[r.num("AreaGroupID")], r.num("AreaID"))
	}
	groupsOf := map[int][]int{} // spell -> the area groups it requires (one, as a rule)
	for _, r := range needs {
		if group, spell := r.num("RequiredAreasID"), r.num("SpellID"); group != 0 && !slices.Contains(groupsOf[spell], group) {
			groupsOf[spell] = append(groupsOf[spell], group)
		}
	}
	spellOf := map[int]int{} // item effect -> spell
	for _, r := range effects {
		spellOf[r.num("ID")] = r.num("SpellID")
	}
	found := map[int]map[string]bool{} // item -> what its spells' areas say
	for _, r := range uses {
		for _, group := range groupsOf[spellOf[r.num("ItemEffectID")]] {
			bg := ""
			if list := areas[group]; len(list) == 1 {
				bg = bgAreas[list[0]]
			}
			id := r.num("ItemID")
			if found[id] == nil {
				found[id] = map[string]bool{}
			}
			found[id][bg] = true
		}
	}
	out := map[int]string{}
	for id, said := range found {
		if len(said) != 1 {
			continue
		}
		for bg := range said {
			if bg != "" {
				out[id] = bg
			}
		}
	}
	return out, nil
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
// of every reward track; the ranks are the rows of the PvP track (pvpCovenant)
// named "Rank N Rewards". The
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
		if m == nil || r.num("CovenantID") != pvpCovenant {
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

// clientFactionNames reads the name of each reputation faction.
func clientFactionNames(build string) (map[int]string, error) {
	rows, err := table(build, "Faction")
	if err != nil {
		return nil, err
	}
	out := map[int]string{}
	for _, r := range rows {
		out[r.num("ID")] = r["Name_lang"]
	}
	return out, nil
}

// sideWords is the client's own wording for the two sides: the rank titles
// only one side has, and the sides' names.
type sideWords struct {
	Titles []string          // every rank title, longest first
	Side   map[string]string // title or side name -> "H" or "A"; a title both sides have is absent
	Names  []string          // the sides' names
}

// clientSideWords reads the rank titles and the sides' names from GlobalStrings.
func clientSideWords(build string) (*sideWords, error) {
	rows, err := table(build, "GlobalStrings")
	if err != nil {
		return nil, err
	}
	out := &sideWords{Side: map[string]string{}}
	sides := map[string]map[string]bool{}
	for _, r := range rows {
		tag, text := r["BaseTag"], strings.TrimSpace(r["TagText_lang"])
		if text == "" {
			continue
		}
		if side := sideNameTags[tag]; side != "" {
			out.Names = append(out.Names, text)
			out.Side[text] = side
			continue
		}
		if m := rankTitleTag.FindStringSubmatch(tag); m != nil {
			if sides[text] == nil {
				sides[text] = map[string]bool{}
				out.Titles = append(out.Titles, text)
			}
			sides[text][map[string]string{"0": "H", "1": "A"}[m[1]]] = true
		}
	}
	for title, of := range sides {
		if len(of) == 1 {
			for side := range of {
				out.Side[title] = side
			}
		}
	}
	if len(out.Titles) == 0 || len(out.Names) != 2 {
		return nil, errors.New("GlobalStrings: the rank titles or the sides' names are missing; the table layout may have changed")
	}
	sort.SliceStable(out.Titles, func(a, b int) bool {
		if len(out.Titles[a]) != len(out.Titles[b]) {
			return len(out.Titles[a]) > len(out.Titles[b])
		}
		return out.Titles[a] < out.Titles[b]
	})
	sort.Strings(out.Names)
	return out, nil
}

// of returns the side a name is worded for: "H", "A", or "" when its words
// do not say. A name that opens with a title is a set's ("Warlord's
// Battlegear"); elsewhere the title stands as a word of its own.
func (w *sideWords) of(name string) string {
	padded := " " + name + " "
	for _, title := range w.Titles {
		if strings.Contains(padded, " "+title+"'s ") {
			return w.Side[title] // the longest title in the name decides, also when both sides have it
		}
	}
	found := ""
	for _, side := range w.Names {
		if strings.Contains(padded, " "+side+" ") {
			if found != "" {
				return ""
			}
			found = w.Side[side]
		}
	}
	return found
}

// spot is where the client says a vendor stands: a zone map and the place on
// it, in hundredths of the map.
type spot struct {
	Map  string // the zone's name as a token: "THE_BARRENS"
	X, Y float64
}

// clientSpots reads where each vendor stands. A vendor row of the appearance
// collection carries a world position; UiMapAssignment gives the world
// rectangle of each zone map, which turns it into a place on that map.
func clientSpots(build string) (map[int]spot, error) {
	sold, err := table(build, "CollectableSourceVendorSparse")
	if err != nil {
		return nil, err
	}
	assigned, err := table(build, "UiMapAssignment")
	if err != nil {
		return nil, err
	}
	maps, err := table(build, "UiMap")
	if err != nil {
		return nil, err
	}
	mapName := map[int]string{}
	for _, r := range maps {
		mapName[r.num("ID")] = r["Name_lang"]
	}
	dec := func(r row, key string) float64 {
		value, _ := strconv.ParseFloat(strings.TrimSpace(r[key]), 64)
		return value
	}
	out := map[int]spot{}
	for _, r := range sold {
		npc, area := r.num("CreatureID"), r.num("AreaTableID")
		if _, done := out[npc]; done || npc == 0 || area == 0 {
			continue
		}
		x, y := dec(r, "VendorPosition_0"), dec(r, "VendorPosition_1")
		for _, a := range assigned {
			if a.num("MapID") != r.num("VendorMapID") || a.num("AreaID") != area {
				continue
			}
			x0, y0, x1, y1 := dec(a, "Region_0"), dec(a, "Region_1"), dec(a, "Region_3"), dec(a, "Region_4")
			name := mapName[a.num("UiMapID")]
			if name == "" || x < x0 || x > x1 || y < y0 || y > y1 || x1 == x0 || y1 == y0 {
				continue
			}
			// The map's width runs along the world's y axis, its height along x,
			// both from the high end.
			u := dec(a, "UiMin_0") + (y1-y)/(y1-y0)*(dec(a, "UiMax_0")-dec(a, "UiMin_0"))
			v := dec(a, "UiMin_1") + (x1-x)/(x1-x0)*(dec(a, "UiMax_1")-dec(a, "UiMin_1"))
			out[npc] = spot{Map: mapToken(name), X: math.Round(u*1000) / 10, Y: math.Round(v*1000) / 10}
			break
		}
	}
	return out, nil
}

// mapToken turns a zone's name into the token the data file uses:
// "The Barrens" -> "THE_BARRENS".
func mapToken(name string) string {
	var b strings.Builder
	for _, c := range strings.ToUpper(name) {
		switch {
		case c >= 'A' && c <= 'Z' || c >= '0' && c <= '9':
			b.WriteRune(c)
		case c == ' ' || c == '-':
			b.WriteByte('_')
		}
	}
	return b.String()
}
