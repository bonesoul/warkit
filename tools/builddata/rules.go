package main

import "regexp"

// How the sources are read: which files, the ids of marks and factions, and
// the words that tell one kind of vendor, seal or rank reward from another.
// No price, vendor or reward is kept here: those are read from AllTheThings,
// Wowhead and the client tables on every run.

// The four Mark of Honor items, by the short key used in the data file.
var markKeys = map[int]string{20558: "WSG", 20559: "AB", 20560: "AV", 274895: "DI"}

const honorCurrency = 1792

// AllTheThings source files (under .contrib/.db/forever) and the battleground
// each one describes ("" for the honor vendors). A city's file describes the
// whole city or zone: Mode says what is read from it.
var attFiles = []struct {
	Path, BG string
	Mode     string // see parseATT
}{
	{Path: "pvp/premier gear.lua"},
	{Path: "pvp/battlegrounds/alterac valley.lua", BG: "AV"},
	{Path: "pvp/battlegrounds/arathi basin.lua", BG: "AB"},
	{Path: "pvp/battlegrounds/warsong gulch.lua", BG: "WSG"},
	{Path: "pvp/battlegrounds/darkspear islands.lua", BG: "DI"},
	// Hall of Legends: Brave Stonehide (officer accessories), Raider Bork (mounts).
	{Path: "zones/kalimdor/1 - orgrimmar.lua", Mode: "city"},
	// Champion's Hall: Master Sergeant Biggins (officer accessories), Lieutenant Karter (mounts).
	{Path: "zones/eastern kingdoms/1 - stormwind city.lua", Mode: "city"},
	// The Gurubashi Arena: its treasure chest and the quest for its trinkets.
	{Path: "zones/eastern kingdoms/stranglethorn vale.lua", Mode: "pvp"},
}

// The PvP vendors are read from AllTheThings: the client has no row for a
// vendor creature. What each one sells is read from the client's vendor
// tables. Kind says what an item sold there gets:
//   - hall: an armor or weapon quartermaster of a hall. Its items name no vendor.
//   - officer: sells the accessories of a rank in a hall. Its items name it.
//   - mounts: sells the mounts of a rank in a hall. Its items name it.
//   - bg: a battleground's supply officer. Its items name it.
type pvpVendor struct {
	ID               int
	Name, Side, Kind string
	BG               string
}

var pvpVendors []pvpVendor

// vendorKinds tells a hall's vendor by its title in AllTheThings, such as
// "Officer Accessories Quartermaster". A vendor in a battleground's file is
// that battleground's supply officer whatever its title.
var vendorKinds = []struct{ Word, Kind string }{
	{"Officer Accessories", "officer"},
	{"Mount", "mounts"},
	{"Armor Quartermaster", "hall"},
	{"Weapons Quartermaster", "hall"},
}

// The two factions every side's battleground factions belong to, in the
// client's Faction table: Alliance Forces and Horde Forces.
var sideFactions = map[int]string{891: "A", 892: "H"}

// The client's interface texts (GlobalStrings) that tell the sides apart:
// PVP_RANK_<n>_0 is the Horde's title of a rank and PVP_RANK_<n>_1 the
// Alliance's ("Warlord", "Field Marshal"), and the two tags below are the
// sides' own names. An item or a set named after one side's title is that
// side's.
var (
	rankTitleTag = regexp.MustCompile(`^PVP_RANK_\d+_([01])(?:_FEMALE)?$`)
	sideNameTags = map[string]string{"FACTION_HORDE": "H", "FACTION_ALLIANCE": "A"}
)

// Race bits of the client's AllowableRace mask that tell the sides apart.
const (
	raceHuman = 1
	raceOrc   = 2
)

// pvpCovenant is the reward track of the client's RenownRewards table that
// holds the PvP ranks.
const pvpCovenant = 46

// honorSold is the bit of ItemSparse.Flags_0 the client sets on every item
// bought for honor: the honor vendors' armor, weapons and accessories, the
// epic pieces and the seals. It is clear on what the same vendors sell for
// gold alone (mounts, tabards, battle standards) and on battleground items.
const honorSold = 0x1000

// honorDirect is a bit of ItemSparse.Flags_1 that, on this build, every item
// bought directly for honor carries beside honorSold, and the seals do not.
// It is only watched: an honor price on an item without it is reported.
const honorDirect = 0x4

// bgAreas is the area of each battleground in the client's AreaTable. An item
// whose spell can be cast only there belongs to that battleground.
var bgAreas = map[int]string{2597: "AV", 3277: "WSG", 3358: "AB", 16606: "DI"}

// openItems are five Horde items of the Darkspear Islands, the lowest of
// their series, with the Alliance item that stands at the same place in the
// Alliance's series. None of the ten has a row in the client's item table or
// among its hotfixes, and none has a vendor among the appearance sources,
// while every other item of both series has both. The five Horde items are in
// the data on Wowhead's word; whether a vendor sells any of the ten is not
// known. The builder reports when one of them gains a row or a source.
var openItems = []struct{ Horde, Alliance int }{
	{272078, 271923}, // Darkspear Raider's Cloak
	{272082, 271927}, // Darkspear Raider's Reaper
	{272086, 271931}, // Darkspear Insurgent's Spellblade
	{272090, 271935}, // Tome of the Darkspear Prophecy
	{272094, 271939}, // Darkspear Skirmisher's Bludgeon
}

// Items the vendors above sell that are left out: the window plans gear and
// rank rewards that are kept, not consumables that are used up.
var skipItems = map[int]string{
	18839: "Combat Healing Potion",
	18841: "Combat Mana Potion",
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
