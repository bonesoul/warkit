package main

import (
	"encoding/binary"
	"strings"
	"testing"
)

// testRow builds an ItemSparse hotfix row: every text column is its own
// name, every number is zero but the ones given.
func testRow(numbers map[string]uint64) []byte {
	var out []byte
	for _, f := range itemSparseLayout {
		for i := 0; i < f.Count; i++ {
			if f.Kind == 's' {
				out = append(out, f.Name...)
				out = append(out, 0)
				continue
			}
			value := numbers[f.Name]
			for b := 0; b < f.Bits/8; b++ {
				out = append(out, byte(value>>(8*b)))
			}
		}
	}
	return out
}

func testRecord(table uint32, id int, status byte, payload []byte) []byte {
	head := make([]byte, hotfixRecord)
	copy(head, hotfixMagic)
	binary.LittleEndian.PutUint32(head[16:], table)
	binary.LittleEndian.PutUint32(head[20:], uint32(id))
	binary.LittleEndian.PutUint32(head[24:], uint32(len(payload)))
	head[28] = status
	return append(head, payload...)
}

func testFile(build uint32, records ...[]byte) []byte {
	out := make([]byte, hotfixHeader)
	copy(out, hotfixMagic)
	binary.LittleEndian.PutUint32(out[4:], hotfixVersion)
	binary.LittleEndian.PutUint32(out[8:], build)
	for _, r := range records {
		out = append(out, r...)
	}
	return out
}

func TestHotfixRows(t *testing.T) {
	helm := testRow(map[string]uint64{"ItemLevel": 60, "RequiredLevel": 55, "AllowableClass": 4, "AllowableRace": 0xFFFFFFFF, "Flags": 0x9000})
	other := testRow(map[string]uint64{"ItemLevel": 61})
	body := testFile(71346,
		testRecord(itemSparseHash, 1, hotfixValid, helm),
		testRecord(0x12345678, 1, hotfixValid, []byte{1, 2, 3}), // another table's row
		testRecord(itemSparseHash, 1, hotfixValid, helm),        // the same row again
		testRecord(itemSparseHash, 2, hotfixValid, helm),
		testRecord(itemSparseHash, 2, hotfixValid, other), // two different rows
		testRecord(itemSparseHash, 3, hotfixValid, helm),
		testRecord(itemSparseHash, 3, 3, nil), // and a record that is not valid
		testRecord(itemSparseHash, 4, 3, nil), // no valid record at all
		testRecord(itemSparseHash, 5, hotfixRemoved, nil),
	)
	rows, skipped, err := hotfixRows(body, 71346)
	if err != nil {
		t.Fatal(err)
	}
	if len(rows) != 1 || skipped.Conflict != 1 || skipped.Mixed != 1 || skipped.NoRow != 2 || skipped.total() != 4 ||
		len(skipped.Removed) != 1 || skipped.Removed[0] != 5 {
		t.Fatalf("got %d rows, skipped %+v", len(rows), *skipped)
	}
	r := rows[1]
	for column, want := range map[string]string{
		"ID": "1", "Display_lang": "Display_lang", "ItemLevel": "60", "RequiredLevel": "55",
		"AllowableClass": "4", "AllowableRace_0": "-1", "Flags_0": "36864", "Flags_4": "36864", "DmgVariance": "0",
	} {
		if r[column] != want {
			t.Errorf("%s = %q, want %q", column, r[column], want)
		}
	}
}

func TestHotfixRowsRejects(t *testing.T) {
	good := testRow(nil)
	for name, body := range map[string][]byte{
		"not a DBCache file":   []byte("something else entirely, and long enough to hold a header"),
		"of build":             testFile(70000, testRecord(itemSparseHash, 1, hotfixValid, good)),
		"past the end":         testFile(71346, testRecord(itemSparseHash, 1, hotfixValid, good))[:hotfixHeader+hotfixRecord+10],
		"does not fit":         testFile(71346, testRecord(itemSparseHash, 1, hotfixValid, good[:len(good)-1])),
		"does not fit the lay": testFile(71346, testRecord(itemSparseHash, 1, hotfixValid, append(good, 0))),
	} {
		if _, _, err := hotfixRows(body, 71346); err == nil || !strings.Contains(err.Error(), name) {
			t.Errorf("%s: got error %v", name, err)
		}
	}
}
