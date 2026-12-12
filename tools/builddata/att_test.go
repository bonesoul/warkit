package main

import (
	"slices"
	"testing"
)

// A vendor's one-line "select" list is what it sells. The longer form, which
// also excludes items, is not read: an excluded item must never become one
// the vendor sells.
func TestParseATTSelect(t *testing.T) {
	text := "root(ROOTS.Zones, {\n" +
		"\tn(VENDORS, {\n" +
		"\t\tn(12793, {\t-- Brave Stonehide <Officer Accessories Quartermaster>\n" +
		"\t\t\tcoord = { 40.6, 69.5, MAP.ORGRIMMAR },\n" +
		"\t\t\tsym = {{ \"select\", \"itemID\", 272589, 272578, 274968 }},\t-- cloaks and a neck\n" +
		"\t\t\traces = HORDE_ONLY,\n" +
		"\t\t\tgroups = {\n" +
		"\t\t\t\ti(274444, {\t-- Greater Insignia of the Horde\n" +
		"\t\t\t\t}),\n" +
		"\t\t\t},\n" +
		"\t\t}),\n" +
		"\t\tn(12792, {\t-- Lady Palanseer <Armor Quartermaster>\n" +
		"\t\t\tsym = {\n" +
		"\t\t\t\tSymSelector.select(\"PREMIER_PVP_HORDE\"),\n" +
		"\t\t\t\t{ \"exclude\", \"itemID\", 272589, 272578, 274968 },\t-- sold by Brave Stonehide\n" +
		"\t\t\t\t{ \"select\", \"itemID\",\n" +
		"\t\t\t\t\t275244,\t-- a seal\n" +
		"\t\t\t\t},\n" +
		"\t\t\t},\n" +
		"\t\t}),\n" +
		"\t}),\n" +
		"})\n"
	vendors := map[int]*vendor{}
	found := parseATT(text, "", map[int]bool{12793: true, 12792: true}, vendors, map[int]*quest{})
	if v := vendors[12793]; v == nil || !slices.Equal(v.Selects, []int{272589, 272578, 274968}) {
		t.Errorf("vendor 12793 selects %v, want the three items of its one-line list", vendors[12793])
	}
	if v := vendors[12792]; v == nil || len(v.Selects) != 0 {
		t.Errorf("vendor 12792 selects %v, want nothing: its list is the longer form", vendors[12792])
	}
	if len(found) != 1 || found[0].ID != 274444 || found[0].NPC != 12793 {
		t.Errorf("found %d items, want the one entry 274444 under vendor 12793", len(found))
	}
}
