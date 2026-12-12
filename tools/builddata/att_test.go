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
	found := parseATT(text, "", "city", vendors, map[int]*quest{})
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

// In a zone's file only what AllTheThings writes inside pvp( ... ) is read:
// the quest and the chest of the arena, and none of the zone's other quests.
func TestParseATTZone(t *testing.T) {
	text := "root(ROOTS.Zones, {\n" +
		"\tn(QUESTS, {\n" +
		"\t\tpvp(q(7838, {\t-- Arena Grandmaster\n" +
		"\t\t\tcost = { { \"i\", 18706, 12 } },\t-- Arena Master (trinket)\n" +
		"\t\t\tgroups = {\n" +
		"\t\t\t\ti(19024),\t-- Arena Grand Master\n" +
		"\t\t\t},\n" +
		"\t\t})),\n" +
		"\t\tq(4621, {\t-- Avast Ye, Admiral!\n" +
		"\t\t\tgroups = {\n" +
		"\t\t\t\ti(12185),\t-- Bloodsail Admiral's Hat\n" +
		"\t\t\t},\n" +
		"\t\t}),\n" +
		"\t}),\n" +
		"\tn(TREASURES, {\n" +
		"\t\tpvp(o(179697, {\t-- Arena Treasure Chest\n" +
		"\t\t\tgroups = {\n" +
		"\t\t\t\ti(18709),\t-- Arena Wristguards\n" +
		"\t\t\t\ti(277534, {\t-- Arena Spoils\n" +
		"\t\t\t\t\ttimeline = { TIMELINE.ADDED_1_60_1 },\n" +
		"\t\t\t\t}),\n" +
		"\t\t\t},\n" +
		"\t\t})),\n" +
		"\t\to(2843, {\t-- Battered Chest\n" +
		"\t\t\tgroups = {\n" +
		"\t\t\t\ti(1234),\t-- something else\n" +
		"\t\t\t},\n" +
		"\t\t}),\n" +
		"\t}),\n" +
		"\tn(VENDORS, {\n" +
		"\t\tn(2483, {\t-- Jaquilina Dramet <Superior Axecrafter>\n" +
		"\t\t\tgroups = {\n" +
		"\t\t\t\ti(12251),\t-- Big Stick\n" +
		"\t\t\t},\n" +
		"\t\t}),\n" +
		"\t}),\n" +
		"})\n"
	vendors, quests := map[int]*vendor{}, map[int]*quest{}
	found := parseATT(text, "", "pvp", vendors, quests)
	if len(found) != 3 {
		t.Fatalf("found %d items, want the quest's reward and the chest's two", len(found))
	}
	if s := found[0]; s.ID != 19024 || s.Quest != 7838 || s.Object != 0 || !s.Zone {
		t.Errorf("first item %+v, want 19024 as the reward of quest 7838", *s)
	}
	for _, s := range found[1:] {
		if s.Object != 179697 || s.Quest != 0 {
			t.Errorf("item %d: object %d, quest %d; want object 179697", s.ID, s.Object, s.Quest)
		}
	}
	if len(vendors) != 0 || len(quests) != 1 || quests[7838] == nil || quests[7838].Name != "Arena Grandmaster" {
		t.Errorf("read %d vendors and %d quests, want no vendor and quest 7838", len(vendors), len(quests))
	}
}

// A vendor's name, title and kind come from its comment and its file.
func TestVendorComment(t *testing.T) {
	for _, c := range []struct{ comment, bg, name, title, kind string }{
		{"Brave Stonehide <Officer Accessories Quartermaster>", "", "Brave Stonehide", "Officer Accessories Quartermaster", "officer"},
		{"Raider Bork <War Mount Quartermaster> [WRATH+] / Raider Bork <Mount Quartermaster>", "", "Raider Bork", "Mount Quartermaster", "mounts"},
		{"Lieutenant Karter <Mount Vendor>", "", "Lieutenant Karter", "Mount Vendor", "mounts"},
		{"Lady Palanseer <Armor Quartermaster>", "", "Lady Palanseer", "Armor Quartermaster", "hall"},
		{"Sergeant Thunderhorn <Weapons Quartermaster>", "", "Sergeant Thunderhorn", "Weapons Quartermaster", "hall"},
		{"Jorek Ironside <Frostwolf Supply Officer> [CATA+] / Jekyll Flandring <Frostwolf Supply Officer>", "AV", "Jekyll Flandring", "Frostwolf Supply Officer", "bg"},
		{"Rutherford Twing", "AB", "Rutherford Twing", "", "bg"},
		{"Kaita Deepforge <Blacksmithing Supplies>", "", "Kaita Deepforge", "Blacksmithing Supplies", ""},
	} {
		name, title := vendorName(c.comment), vendorTitle(c.comment)
		if kind := vendorKind(title, c.bg); name != c.name || title != c.title || kind != c.kind {
			t.Errorf("%q: got %q, %q, %q; want %q, %q, %q", c.comment, name, title, kind, c.name, c.title, c.kind)
		}
	}
}
