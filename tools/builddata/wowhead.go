package main

import (
	"encoding/json"
	"encoding/xml"
	"fmt"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// Wowhead's WoW Forever database, read through its XML item feed: one small
// file per item, made for programs to read. It has the facts of the items
// that exist only as server hotfixes, for which the client table has no row.
// Its tooltip also names the PvP rank an item needs: with -check that rank is
// compared with the one of the client's RenownRewards table.
//
// Only the items without a client row are looked up (see run), and with
// -check the ranked ones too, one request at a time.
const wowheadItem = "https://www.wowhead.com/forever/item=%d&xml"

// whItem is what the feed says about one item.
type whItem struct {
	Found    bool // false: Wowhead has no such item
	Name     string
	Quality  int
	ItemLvl  int
	ReqLvl   int
	Inv      int // inventory type, numbered as in the client table
	Class    int
	Subclass int
	Buy      int // vendor price in copper, before any discount
	Faction  int // required faction, 0 for none
	Standing int // required standing, counted from 0 (Hated) like the client table
	Rank     int // required PvP rank, 0 for none
	// Where the feed says the item comes from, when it names one place:
	Vendor    int // the vendor that sells it
	Chest     int // the item it is found in
	Quest     int // the quest it is a reward of
	QuestName string
}

type whFeed struct {
	Error string `xml:"error"`
	Item  struct {
		Name    string `xml:"name"`
		Level   int    `xml:"level"`
		Quality struct {
			ID int `xml:"id,attr"`
		} `xml:"quality"`
		Class struct {
			ID int `xml:"id,attr"`
		} `xml:"class"`
		Subclass struct {
			ID int `xml:"id,attr"`
		} `xml:"subclass"`
		Slot struct {
			ID int `xml:"id,attr"`
		} `xml:"inventorySlot"`
		JSON    string `xml:"json"`
		Tooltip string `xml:"htmlTooltip"`
		Equip   string `xml:"jsonEquip"`
	} `xml:"item"`
}

// "Requires Knight / Stone Guard (Rank 6)" in a tooltip.
var whRankRe = regexp.MustCompile(`Requires [^<>()]*\(Rank (\d+)\)`)

// parseWowhead reads one file of the item feed.
func parseWowhead(body []byte) (*whItem, error) {
	var feed whFeed
	if err := xml.Unmarshal(body, &feed); err != nil {
		return nil, err
	}
	if feed.Error != "" {
		if strings.Contains(strings.ToLower(feed.Error), "not found") {
			return &whItem{}, nil
		}
		return nil, fmt.Errorf("the feed answered %q", feed.Error)
	}
	if strings.TrimSpace(feed.Item.Name) == "" {
		return nil, fmt.Errorf("no item in the answer; the feed's layout may have changed")
	}
	out := &whItem{Found: true, Name: strings.TrimSpace(feed.Item.Name), Quality: feed.Item.Quality.ID,
		ItemLvl: feed.Item.Level, Inv: feed.Item.Slot.ID, Class: feed.Item.Class.ID, Subclass: feed.Item.Subclass.ID}
	// jsonEquip is the inside of a JSON object, without the braces.
	var equip struct {
		Buy      int `json:"buyprice"`
		ReqLvl   int `json:"reqlevel"`
		Faction  int `json:"reqfaction"`
		Standing int `json:"reqrep"`
	}
	if text := strings.TrimSpace(feed.Item.Equip); text != "" {
		if err := json.Unmarshal([]byte("{"+text+"}"), &equip); err != nil {
			return nil, fmt.Errorf("jsonEquip: %w", err)
		}
	}
	out.Buy, out.ReqLvl, out.Faction, out.Standing = equip.Buy, equip.ReqLvl, equip.Faction, equip.Standing
	// json is the inside of a JSON object too. Its "sourcemore" names where
	// the item comes from: t says what kind of thing (1 a creature, 3 an
	// item, 5 a quest), ti is its id, n its name. A list with more than one
	// entry, or of a kind not known here, names nothing.
	var more struct {
		Source     []int `json:"source"` // 5: sold by a vendor
		Sourcemore []struct {
			T  int    `json:"t"`
			TI int    `json:"ti"`
			N  string `json:"n"`
		} `json:"sourcemore"`
	}
	if text := strings.TrimSpace(feed.Item.JSON); text != "" {
		if err := json.Unmarshal([]byte("{"+text+"}"), &more); err == nil && len(more.Sourcemore) == 1 {
			switch from := more.Sourcemore[0]; from.T {
			case 1:
				if slices.Contains(more.Source, 5) {
					out.Vendor = from.TI
				}
			case 3:
				out.Chest = from.TI
			case 5:
				out.Quest, out.QuestName = from.TI, from.N
			}
		}
	}
	if m := whRankRe.FindStringSubmatch(feed.Item.Tooltip); m != nil {
		out.Rank, _ = strconv.Atoi(m[1])
	}
	return out, nil
}

// wowhead looks items up, each one once.
type wowhead struct {
	seen map[int]*whItem
}

func (w *wowhead) item(id int) (*whItem, error) {
	if found, ok := w.seen[id]; ok {
		return found, nil
	}
	body, err := fetch(fmt.Sprintf("wowhead/item-%d.xml", id), fmt.Sprintf(wowheadItem, id))
	if err != nil {
		return nil, err
	}
	found, err := parseWowhead(body)
	if err != nil {
		return nil, fmt.Errorf("wowhead item %d: %w", id, err)
	}
	if w.seen == nil {
		w.seen = map[int]*whItem{}
	}
	w.seen[id] = found
	return found, nil
}

// row gives the item's facts under the client table's column names, so an
// item without a row there is handled like any other.
func (i *whItem) row() row {
	n := strconv.Itoa
	return row{"Display_lang": i.Name, "OverallQualityID": n(i.Quality), "ItemLevel": n(i.ItemLvl),
		"RequiredLevel": n(i.ReqLvl), "InventoryType": n(i.Inv), "BuyPrice": n(i.Buy),
		"MinFactionID": n(i.Faction), "MinReputation": n(i.Standing)}
}
