package main

import "regexp"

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

// The PvP vendors. The client has no row for a vendor creature, so who each
// one is (name, side, battleground) is kept here; what each one sells is read
// from the client's vendor tables. Kind says what an item sold there gets:
//   - hall: an armor or weapon quartermaster of a hall. Its items name no vendor.
//   - officer: sells the accessories of a rank in a hall. Its items name it.
//   - mounts: sells the mounts of a rank in a hall. Its items name it.
//   - bg: a battleground's supply officer. Its items name it.
//   - other: sells both sides' gear. It says nothing about an item's side.
//
// Where two vendors of a side sell the same, the first in the list is named.
// The list is checked on every run: against the reputation its stock needs
// and against the names and sides in AllTheThings.
var pvpVendors = []struct {
	ID               int
	Name, Side, Kind string
	BG               string
}{
	{12792, "Lady Palanseer", "H", "hall", ""},
	{14581, "Sergeant Thunderhorn", "H", "hall", ""},
	{12793, "Brave Stonehide", "H", "officer", ""},
	{12796, "Raider Bork", "H", "mounts", ""},
	{12777, "Captain Dirgehammer", "A", "hall", ""},
	{12782, "Captain O'Neal", "A", "hall", ""},
	{12781, "Master Sergeant Biggins", "A", "officer", ""},
	{12783, "Lieutenant Karter", "A", "mounts", ""},
	{13218, "Grunnda Wolfheart", "H", "bg", "AV"},
	{13219, "Jekyll Flandring", "H", "bg", "AV"},
	{13216, "Gaelden Hammersmith", "A", "bg", "AV"},
	{13217, "Thanthaldis Snowgleam", "A", "bg", "AV"},
	{15126, "Rutherford Twing", "H", "bg", "AB"},
	{15127, "Samuel Hawke", "A", "bg", "AB"},
	{14754, "Kelm Hargunth", "H", "bg", "WSG"},
	{14753, "Illiyana Moonblaze", "A", "bg", "WSG"},
	{263570, "Creeg Bothunk", "H", "bg", "DI"},
	{263569, "Bryanna Embreeze", "A", "bg", "DI"},
	// The Dalaran Underbelly: they sell the gear of both sides.
	{32333, "\"Dapper\" Danik Blackshaft", "", "other", ""},
	{32334, "Nixi Fireclaw", "", "other", ""},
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

// Honor vendor items that are in no set and have no appearance, so that
// neither ItemSet nor the vendor tables list them: the seals, the insignias
// and the battle standards, by their whole name in the client's item table.
var honorNames = []*regexp.Regexp{
	regexp.MustCompile(`^Premier Emboldened .* Seal$`),
	regexp.MustCompile(`^Greater Insignia of the (Horde|Alliance)$`),
	regexp.MustCompile(`^Premier .*Insignia$`),
	regexp.MustCompile(`^(Horde|Alliance) Battle Standard$`),
}

// The PvP mounts in the client's item table: a mount (item class and subclass
// below) for one side's races, at this level and gold price.
const (
	mountClass    = 15
	mountSubclass = 5
	mountLevel    = 40
	mountPrice    = 1000000 // copper
)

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

// What an honor vendor item costs. The client's cost table has every price as
// a row, but no table ties an item to its row; the price follows the item's
// quality, item level and slot, not its side or class. Marks is the number of
// marks of battleground BG. A price here that is no row of the cost table is
// reported and not used; AllTheThings, which records the price of one side's
// items, is compared with each.
var honorPrices = []struct {
	Quality, ItemLvl int
	Invs             []int
	Honor, Marks     int
	BG               string
}{
	{3, 60, []int{1}, 9000, 15, "AV"},
	{3, 60, []int{2, 8}, 7500, 10, "DI"},
	{3, 60, []int{3}, 6350, 10, "AB"},
	{3, 60, []int{5}, 9350, 15, "AB"},
	{3, 60, []int{6}, 6000, 10, "AB"},
	{3, 60, []int{7}, 9000, 15, "WSG"},
	{3, 60, []int{9}, 4500, 10, "WSG"},
	{3, 60, []int{10}, 7500, 10, "WSG"},
	{3, 60, []int{16}, 4500, 10, "AB"},
	{4, 65, []int{13, 15, 21, 22, 26}, 12000, 10, "DI"},
	{4, 65, []int{14, 23}, 10500, 10, "DI"},
	{4, 65, []int{17}, 22500, 20, "AV"},
	{3, 1, []int{12}, 5250, 0, ""},
}

// honorCostRows are the rows of the client's cost table (ItemExtendedCost) that
// ask for honor, as they were when the prices above were last looked at: row
// id to price, in the form "honor,mark=count". No table says which item uses
// which row, so a row that changes cannot be followed to its items: the run
// stops, and a person looks at the prices again. A row that is new or gone is
// reported.
var honorCostRows = map[int]string{
	11575: "9000,AV=15",
	11576: "6350,AB=10",
	11577: "4500,AB=10",
	11578: "9350,AB=15",
	11579: "4500,WSG=10",
	11580: "7500,WSG=10",
	11581: "6000,AB=10",
	11582: "9000,WSG=15",
	11583: "7500,DI=10",
	11584: "2650",
	11585: "2250",
	11586: "1200",
	11587: "2650",
	11588: "1200",
	11589: "2250",
	11590: "1500",
	11591: "2650",
	11592: "1500",
	11593: "12000,DI=10",
	11594: "22500,AV=20",
	11595: "7500,DI=10",
	11596: "5250",
	11706: "10500,DI=10",
}

// sealPrices is the honor an Emboldened Seal costs, by the inventory type it
// upgrades.
var sealPrices = map[int]int{1: 2650, 5: 2650, 7: 2650, 3: 2250, 10: 2250, 6: 1500, 8: 1500, 9: 1200}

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
