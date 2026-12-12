package main

import "testing"

// Where an item comes from, as the feed's "sourcemore" names it. The vendor
// and the chest are in the form Wowhead answered with on 2026-12-12; the
// quest is in the same form with kind 5, which no answer read so far shows.
func TestParseWowheadSource(t *testing.T) {
	feed := func(json string) []byte {
		return []byte(`<?xml version="1.0" encoding="UTF-8"?><wowhead><item id="1"><name><![CDATA[Thing]]></name>` +
			`<level>20</level><quality id="1">Common</quality><class id="4"><![CDATA[Armor]]></class>` +
			`<subclass id="1"><![CDATA[Cloth]]></subclass><inventorySlot id="19">Tabard</inventorySlot>` +
			`<htmlTooltip><![CDATA[<b>Thing</b>]]></htmlTooltip><json><![CDATA[` + json + `]]></json>` +
			`<jsonEquip><![CDATA["reqlevel":40]]></jsonEquip></item></wowhead>`)
	}
	for name, c := range map[string]struct {
		json                 string
		vendor, chest, quest int
		questName            string
	}{
		"a vendor":                 {`"id":1,"source":[5],"sourcemore":[{"n":"Lieutenant Karter","t":1,"ti":12783}]`, 12783, 0, 0, ""},
		"a bag":                    {`"id":1,"source":[2],"sourcemore":[{"icon":"inv_misc_bag_12","n":"Arena Spoils","q":2,"t":3,"ti":277534}]`, 0, 277534, 0, ""},
		"a quest":                  {`"id":1,"source":[4],"sourcemore":[{"n":"Take Full Control","t":5,"ti":98916}]`, 0, 0, 98916, "Take Full Control"},
		"a creature that drops it": {`"id":1,"source":[2],"sourcemore":[{"n":"Somebody","t":1,"ti":77}]`, 0, 0, 0, ""},
		"two places":               {`"id":1,"source":[5],"sourcemore":[{"n":"A","t":1,"ti":1},{"n":"B","t":1,"ti":2}]`, 0, 0, 0, ""},
		"no place":                 {`"id":1,"source":[3],"sourcemore":[{"p":2}]`, 0, 0, 0, ""},
		"no sourcemore":            {`"id":1,"source":[5]`, 0, 0, 0, ""},
	} {
		got, err := parseWowhead(feed(c.json))
		if err != nil {
			t.Errorf("%s: %v", name, err)
			continue
		}
		if got.Vendor != c.vendor || got.Chest != c.chest || got.Quest != c.quest || got.QuestName != c.questName {
			t.Errorf("%s: got vendor %d, chest %d, quest %d %q", name, got.Vendor, got.Chest, got.Quest, got.QuestName)
		}
	}
}
