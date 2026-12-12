package main

// Hand-kept facts that neither source carries. Everything else is read from
// AllTheThings and the client tables on every run.

// The four Mark of Honor items, by the short key used in the data file.
var markKeys = map[int]string{20558: "WSG", 20559: "AB", 20560: "AV", 274895: "DI"}

const honorCurrency = 1792

// AllTheThings source files (under .contrib/.db/forever/pvp) and the
// battleground each one describes ("" for the honor vendors' Premier gear).
var attFiles = []struct{ Path, BG string }{
	{"premier gear.lua", ""},
	{"battlegrounds/alterac valley.lua", "AV"},
	{"battlegrounds/arathi basin.lua", "AB"},
	{"battlegrounds/warsong gulch.lua", "WSG"},
	{"battlegrounds/darkspear islands.lua", "DI"},
}

// Reputation faction of each battleground, by side. Used when the client
// table gives a required standing without naming the faction.
var bgFactions = map[string]map[string]int{
	"AV":  {"H": 729, "A": 730},
	"AB":  {"H": 510, "A": 509},
	"WSG": {"H": 889, "A": 890},
	"DI":  {"H": 2798, "A": 2799},
}

// Faction constants used in the AllTheThings files.
var attFactions = map[string]int{
	"FACTION_FROSTWOLF_CLAN":          729,
	"FACTION_STORMPIKE_GUARD":         730,
	"FACTION_THE_DEFILERS":            510,
	"FACTION_THE_LEAGUE_OF_ARATHOR":   509,
	"FACTION_WARSONG_OUTRIDERS":       889,
	"FACTION_SILVERWING_SENTINELS":    890,
	"FACTION_DARKSPEAR_RAIDERS":       2798,
	"FACTION_THERAMORE_EXPEDITIONARY": 2799,
}

// Standing names to the game's standing id (4 Neutral ... 8 Exalted).
var standingIDs = map[string]int{
	"NEUTRAL": 4, "FRIENDLY": 5, "HONORED": 6, "REVERED": 7, "EXALTED": 8,
}

// PvP rank needed to buy each Emboldened Seal, by the slot it upgrades
// (inventory type). Not in the client data (RequiredPVPRank is 0 for every
// Forever item) and not in AllTheThings; the same in every guide checked on
// 2026-12-12. An epic Premier piece takes its rank from its seal.
var sealRanks = map[int]int{
	9:  8,  // wrist
	6:  8,  // waist
	8:  9,  // feet
	10: 10, // hands
	3:  12, // shoulder
	7:  12, // legs
	1:  13, // head
	5:  13, // chest
}

// Word in a seal's name to the inventory type it upgrades.
var sealSlots = []struct {
	Word string
	Inv  int
}{
	{"Wrist", 9}, {"Bracer", 9}, {"Belt", 6}, {"Waist", 6}, {"Feet", 8}, {"Boot", 8},
	{"Hands", 10}, {"Glove", 10}, {"Shoulder", 3}, {"Legs", 7}, {"Leg", 7},
	{"Head", 1}, {"Helm", 1}, {"Chest", 5},
}

// PvP rank of the other honor vendor items, by words in the item name.
// The first match wins. Same provenance as sealRanks.
var nameRanks = []struct {
	Word string
	Rank int
}{
	{"High Warlord's", 14}, {"Grand Marshal's", 14},
	{"Senior Sergeant's Insignia", 4}, {"Master Sergeant's Insignia", 4},
	{"Sergeant's Cloak", 3}, {"Sergeant's Cape", 3},
	{"Greater Insignia of the", 2},
}

// Class bits of ItemSparse.AllowableClass.
var classBits = []struct {
	Bit  int
	Name string
}{
	{1, "WARRIOR"}, {2, "PALADIN"}, {4, "HUNTER"}, {8, "ROGUE"}, {16, "PRIEST"},
	{64, "SHAMAN"}, {128, "MAGE"}, {256, "WARLOCK"}, {1024, "DRUID"},
}

// Armor subclass (item class 4) to the name used in the data file.
var armorTypes = map[int]string{1: "CLOTH", 2: "LEATHER", 3: "MAIL", 4: "PLATE"}
