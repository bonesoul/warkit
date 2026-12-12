package main

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"math"
	"strconv"
	"strings"
)

// Hotfix rows of the client's item table.
//
// Some items exist only as a server hotfix: the client table read from
// wago.tools has no row for them, the game does. A client keeps the hotfixes
// it was sent in its DBCache.bin file. Raidbots collects that file for each
// build and offers it for anyone to use (https://www.raidbots.com/developers);
// it is read here for the rows of ItemSparse.

const (
	// %s is the build's number, the last part of its version.
	hotfixFile = "https://storage.googleapis.com/raidbots-static/wow/%s/enUS/DBCache.bin"

	hotfixMagic    = "XFTH"
	hotfixVersion  = 9
	hotfixHeader   = 44         // magic, version, build, a 32 byte digest
	hotfixRecord   = 32         // magic, region, push, unique id, table, record, size, status
	hotfixValid    = 1          // status of a record that carries a row
	hotfixRemoved  = 2          // status public readers of the format take to mean "row removed"
	itemSparseHash = 0x919BE54E // the table's name as the file writes it
)

// hotField is one column of a hotfix row. Kind is 's' for text that ends at a
// zero byte, 'f' for a float, 'i' and 'u' for a signed and an unsigned whole
// number of Bits bits. A column with Count above one is written as Name_0,
// Name_1 and so on, as in the table's CSV.
type hotField struct {
	Name  string
	Kind  byte
	Bits  int
	Count int
}

// itemSparseLayout is the order and size of ItemSparse's columns in a hotfix
// row, for the layout WoW Forever 1.60.1 uses (6FCC3191 in the definitions at
// https://github.com/wowdev/WoWDBDefs). A row that does not fit it exactly is
// an error: the layout has changed, and this list has to follow.
var itemSparseLayout = []hotField{
	{"Description_lang", 's', 0, 1}, {"Display3_lang", 's', 0, 1}, {"Display2_lang", 's', 0, 1},
	{"Display1_lang", 's', 0, 1}, {"Display_lang", 's', 0, 1}, {"ExpansionID", 'i', 32, 1},
	{"DmgVariance", 'f', 32, 1}, {"LimitCategory", 'i', 32, 1}, {"DurationInInventory", 'u', 32, 1},
	{"QualityModifier", 'f', 32, 1}, {"BagFamily", 'u', 32, 1}, {"StartQuestID", 'i', 32, 1},
	{"LanguageID", 'i', 32, 1}, {"ItemRange", 'f', 32, 1}, {"StatPercentageOfSocket", 'f', 32, 10},
	{"StatPercentEditor", 'i', 32, 10}, {"StatModifier_bonusStat", 'i', 32, 10}, {"Stackable", 'i', 32, 1},
	{"MaxCount", 'i', 32, 1}, {"MinReputation", 'i', 32, 1}, {"RequiredAbility", 'u', 32, 1},
	{"AllowableRace", 'i', 32, 2}, {"SellPrice", 'u', 32, 1}, {"BuyPrice", 'u', 32, 1},
	{"VendorStackCount", 'u', 32, 1}, {"PriceVariance", 'f', 32, 1}, {"PriceRandomValue", 'f', 32, 1},
	{"Flags", 'i', 32, 5}, {"OppositeFactionItemID", 'i', 32, 1}, {"ModifiedCraftingReagentItemID", 'i', 32, 1},
	{"ContentTuningID", 'i', 32, 1}, {"PlayerLevelToItemLevelCurveID", 'i', 32, 1},
	{"ItemLevelOffsetCurveID", 'i', 32, 1}, {"ItemLevelOffsetItemLevel", 'i', 32, 1}, {"ItemSquishEraID", 'i', 32, 1},
	{"ItemNameDescriptionID", 'u', 16, 1}, {"RequiredTransmogHoliday", 'u', 16, 1}, {"RequiredHoliday", 'u', 16, 1},
	{"Gem_properties", 'u', 16, 1}, {"Socket_match_enchantment_ID", 'u', 16, 1}, {"TotemCategoryID", 'u', 16, 1},
	{"InstanceBound", 'u', 16, 1}, {"ZoneBound", 'u', 16, 2}, {"ItemSet", 'u', 16, 1}, {"LockID", 'u', 16, 1},
	{"PageID", 'u', 16, 1}, {"ItemDelay", 'u', 16, 1}, {"MinFactionID", 'u', 16, 1}, {"RequiredSkillRank", 'u', 16, 1},
	{"RequiredSkill", 'u', 16, 1}, {"ItemLevel", 'u', 16, 1}, {"AllowableClass", 'i', 16, 1},
	{"ArtifactID", 'u', 8, 1}, {"SpellWeight", 'u', 8, 1}, {"SpellWeightCategory", 'u', 8, 1},
	{"SocketType", 'u', 8, 3}, {"SheatheType", 'u', 8, 1}, {"Material", 'u', 8, 1}, {"PageMaterialID", 'u', 8, 1},
	{"Bonding", 'u', 8, 1}, {"DamageType", 'u', 8, 1}, {"ContainerSlots", 'u', 8, 1}, {"RequiredPVPMedal", 'u', 8, 1},
	{"RequiredPVPRank", 'i', 8, 1}, {"RequiredLevel", 'i', 8, 1}, {"InventoryType", 'i', 8, 1},
	{"OverallQualityID", 'i', 8, 1}, {"AmmunitionType", 'u', 8, 1},
}

var errHotfixLayout = errors.New("a row of ItemSparse does not fit the layout of hotfix.go; the table layout may have changed")

// hotfixSkipped says why items of a DBCache file were left out. A file holds
// every record the client was sent for an item, with a status each; which of
// several the game itself uses is not written in it. Only an item whose
// records are all valid and all carry the same row is used.
type hotfixSkipped struct {
	NoRow    int   // no valid record at all
	Mixed    int   // one valid row, beside a record that is not valid
	Conflict int   // valid records that carry different rows
	Removed  []int // the items with a record of status hotfixRemoved, whatever else they have
}

func (s *hotfixSkipped) total() int { return s.NoRow + s.Mixed + s.Conflict }

// hotfixRows returns the ItemSparse rows of a DBCache file, by item, and what
// was left out.
func hotfixRows(body []byte, build int) (map[int]row, *hotfixSkipped, error) {
	if len(body) < hotfixHeader || string(body[:4]) != hotfixMagic {
		return nil, nil, errors.New("not a DBCache file")
	}
	if version := binary.LittleEndian.Uint32(body[4:]); version != hotfixVersion {
		return nil, nil, fmt.Errorf("DBCache version %d, not %d", version, hotfixVersion)
	}
	if found := binary.LittleEndian.Uint32(body[8:]); int(found) != build {
		return nil, nil, fmt.Errorf("DBCache file of build %d, not %d", found, build)
	}
	payloads := map[int][]byte{}
	invalid := map[int]bool{}  // items with a record that is not valid
	conflict := map[int]bool{} // items with two different valid rows
	removed := map[int]bool{}
	for at := hotfixHeader; at < len(body); {
		if at+hotfixRecord > len(body) || string(body[at:at+4]) != hotfixMagic {
			return nil, nil, fmt.Errorf("DBCache: no record at byte %d", at)
		}
		table := binary.LittleEndian.Uint32(body[at+16:])
		id := int(binary.LittleEndian.Uint32(body[at+20:]))
		size := int(binary.LittleEndian.Uint32(body[at+24:]))
		status := body[at+28]
		at += hotfixRecord
		if size < 0 || at+size > len(body) {
			return nil, nil, fmt.Errorf("DBCache: record of item %d runs past the end of the file", id)
		}
		payload := body[at : at+size]
		at += size
		if table != itemSparseHash {
			continue
		}
		switch old, ok := payloads[id]; {
		case status != hotfixValid || size == 0:
			invalid[id] = true
			if status == hotfixRemoved {
				removed[id] = true
			}
		case !ok:
			payloads[id] = payload
		case !bytes.Equal(old, payload):
			conflict[id] = true
		}
	}
	rows := map[int]row{}
	skipped := &hotfixSkipped{Removed: sortedInts(removed)}
	for id := range invalid {
		if _, ok := payloads[id]; !ok {
			skipped.NoRow++
		}
	}
	for id, payload := range payloads {
		switch {
		case conflict[id]:
			skipped.Conflict++
			continue
		case invalid[id]:
			skipped.Mixed++
			continue
		}
		r, err := hotfixRow(payload)
		if err != nil {
			return nil, nil, fmt.Errorf("item %d: %w", id, err)
		}
		r["ID"] = strconv.Itoa(id)
		rows[id] = r
	}
	return rows, skipped, nil
}

// hotfixRow reads one ItemSparse row.
func hotfixRow(payload []byte) (row, error) {
	r := row{}
	at := 0
	for _, f := range itemSparseLayout {
		for i := 0; i < f.Count; i++ {
			name := f.Name
			if f.Count > 1 {
				name += "_" + strconv.Itoa(i)
			}
			if f.Kind == 's' {
				end := bytes.IndexByte(payload[at:], 0)
				if end < 0 {
					return nil, errHotfixLayout
				}
				r[name] = string(payload[at : at+end])
				at += end + 1
				continue
			}
			size := f.Bits / 8
			if at+size > len(payload) {
				return nil, errHotfixLayout
			}
			var raw uint64
			for b := size - 1; b >= 0; b-- {
				raw = raw<<8 | uint64(payload[at+b])
			}
			at += size
			switch f.Kind {
			case 'f':
				r[name] = strconv.FormatFloat(float64(math.Float32frombits(uint32(raw))), 'g', -1, 32)
			case 'u':
				r[name] = strconv.FormatUint(raw, 10)
			default:
				shift := 64 - f.Bits
				r[name] = strconv.FormatInt(int64(raw<<shift)>>shift, 10)
			}
		}
	}
	if at != len(payload) {
		return nil, errHotfixLayout
	}
	return r, nil
}

// clientHotfixes returns the hotfix rows of ItemSparse for a build. The file
// is not the client's own table, and may be missing for a new build: an error
// here is not the end of the run, the items it would have filled are then
// asked of Wowhead.
func clientHotfixes(build string) (map[int]row, *hotfixSkipped, error) {
	number := build[strings.LastIndex(build, ".")+1:]
	n, err := strconv.Atoi(number)
	if err != nil {
		return nil, nil, fmt.Errorf("build %q has no number", build)
	}
	body, err := fetch("raidbots/"+number+"/DBCache.bin", fmt.Sprintf(hotfixFile, number))
	if err != nil {
		return nil, nil, err
	}
	return hotfixRows(body, n)
}
