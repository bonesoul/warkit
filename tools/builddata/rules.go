package main

// Hand-kept facts that neither source carries. Everything else is read from
// AllTheThings and the client tables on every run.

// The four Mark of Honor items, by the short key used in the data file.
var markKeys = map[int]string{20558: "WSG", 20559: "AB", 20560: "AV", 274895: "DI"}

const honorCurrency = 1792

// AllTheThings source files (under .contrib/.db/forever) and the battleground
// each one describes ("" for the honor vendors). A city's file describes the
// whole city: only what the vendors named in NPCs sell is read from it.
var attFiles = []struct {
	Path, BG string
	NPCs     []int
}{
	{Path: "pvp/premier gear.lua"},
	{Path: "pvp/battlegrounds/alterac valley.lua", BG: "AV"},
	{Path: "pvp/battlegrounds/arathi basin.lua", BG: "AB"},
	{Path: "pvp/battlegrounds/warsong gulch.lua", BG: "WSG"},
	{Path: "pvp/battlegrounds/darkspear islands.lua", BG: "DI"},
	// Hall of Legends: Brave Stonehide (officer accessories), Raider Bork (mounts).
	{Path: "zones/kalimdor/1 - orgrimmar.lua", NPCs: []int{12793, 12796}},
	// Champion's Hall: Master Sergeant Biggins (officer accessories), Lieutenant Karter (mounts).
	{Path: "zones/eastern kingdoms/1 - stormwind city.lua", NPCs: []int{12781, 12783}},
}

// The honor vendors, whose stock is checked against the client's own vendor
// tables: the armor and weapon quartermasters and the officer accessory
// vendors of both halls, and the two vendors of the Dalaran Underbelly.
var honorVendors = []int{12792, 12777, 14581, 12782, 12793, 12781, 32333, 32334}

// Items the vendors above sell that are left out: the window plans gear and
// rank rewards that are kept, not consumables that are used up.
var skipItems = map[int]string{
	18839: "Combat Healing Potion",
	18841: "Combat Mana Potion",
}

// Rewards that AllTheThings does not list in a place this program reads. The
// item facts come from the client table or Wowhead like any other item's; only
// where the reward comes from is written here. Checked on Wowhead's WoW Forever
// database on 2026-12-12.
//   - quest: the reward of Quest. BG and Side as for the battleground quests.
//   - chest: found in Chest, an item (the Arena Spoils bag of the Gurubashi
//     Arena's treasure chest).
var extraItems = []struct {
	ID        int
	Source    string
	BG, Side  string
	Quest     int
	QuestName string
	Chest     int
}{
	{ID: 276502, Source: "quest", BG: "DI", Side: "H", Quest: 98916, QuestName: "Take Full Control"},
	{ID: 276504, Source: "quest", BG: "DI", Side: "A", Quest: 98917, QuestName: "Darkspear Island Domination"},
	{ID: 19024, Source: "quest", Quest: 7838, QuestName: "Arena Grandmaster"}, // Arena Grand Master, for 12 Arena Master trinkets
	{ID: 18706, Source: "chest", Chest: 277534},                               // Arena Master
	{ID: 18709, Source: "chest", Chest: 277534},                               // Arena Wristguards
	{ID: 18710, Source: "chest", Chest: 277534},                               // Arena Bracers
	{ID: 18711, Source: "chest", Chest: 277534},                               // Arena Bands
	{ID: 18712, Source: "chest", Chest: 277534},                               // Arena Vambraces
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

// Word in a seal's name to the inventory type it upgrades.
var sealSlots = []struct {
	Word string
	Inv  int
}{
	{"Wrist", 9}, {"Bracer", 9}, {"Belt", 6}, {"Waist", 6}, {"Feet", 8}, {"Boot", 8},
	{"Hands", 10}, {"Glove", 10}, {"Shoulder", 3}, {"Legs", 7}, {"Leg", 7},
	{"Head", 1}, {"Helm", 1}, {"Chest", 5},
}

// What a rank reward stands for. The client's RenownRewards table lists what
// each PvP rank unlocks ("Rank 8 Rewards": "Elite Wrist Upgrade"); the first
// Word found in a reward's description says which items it means:
//   - seal: the Emboldened Seal of the slot Inv, and with it the epic pieces
//   - slot: the honor vendor items worn in inventory type Inv
//   - tabard: a side's tabards, the dearer one for the higher rank
//   - standard, mount, weapon: the battle standards, the mounts, the weapons
//   - none: not in the data (the combat potions)
//
// A reward that matches no word is reported, so a new rank reward is noticed.
var rewardKinds = []struct {
	Word, Kind string
	Inv        int
}{
	{"Tabard", "tabard", 0}, {"Insignia", "slot", 12}, {"Cloak", "slot", 16}, {"Necklace", "slot", 2},
	{"Battle Standard", "standard", 0}, {"Mount", "mount", 0}, {"Weapon", "weapon", 0},
	{"Wrist", "seal", 9}, {"Waist", "seal", 6}, {"Boot", "seal", 8}, {"Glove", "seal", 10},
	{"Leg", "seal", 7}, {"Shoulder", "seal", 3}, {"Chest", "seal", 5}, {"Helmet", "seal", 1},
	{"Potion", "none", 0},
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
