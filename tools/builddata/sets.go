package main

import (
	"fmt"
	"slices"
	"strings"
)

// The Premier sets, from the client's ItemSet table. A rare set and the epic
// set it is upgraded to carry the same name behind a rank title of their
// side: "Champion's Battlegear" and "Warlord's Battlegear". A set holds six
// of a class's eight pieces; the wrist and waist pieces are told by the word
// the names of a pair's pieces share ("Mortarplate"), which finds them in the
// client's item table.

// premierPair is a rare Premier set and its epic set.
type premierPair struct {
	Key        string // the side and the name both sets share: "H/Battlegear"
	Side       string
	Rare, Epic []int
	Word       string // the word the names of all its pieces share; "" when there is not exactly one
}

// opening returns the rank title a name opens with and its side: "Warlord"
// and "H" for "Warlord's Battlegear". The side is "" for a title both sides
// have; the title is "" when the name opens with none.
func (w *sideWords) opening(name string) (title, side string) {
	for _, t := range w.Titles {
		if strings.HasPrefix(name, t+"'s ") {
			return t, w.Side[t]
		}
	}
	return "", ""
}

// strip returns the words of a name without the rank title in it.
func (w *sideWords) strip(name string) []string {
	padded := " " + name + " "
	for _, t := range w.Titles {
		if strings.Contains(padded, " "+t+"'s ") {
			padded = strings.Replace(padded, " "+t+"'s ", " ", 1)
			break
		}
	}
	return strings.Fields(padded)
}

// premierPairs finds the pairs. sparse is the client's item table and hall
// the items the halls' quartermasters sell: a rare set counts when they sell
// a piece of it, which leaves out the sets of older ranks that the table
// still carries. every is the words all pairs' pieces share ("Premier"). The
// notes say what did not fit.
func premierPairs(sets [][]int, setNames []string, words *sideWords, sparse map[int]row, hall map[int]bool) (pairs []*premierPair, every []string, notes []string) {
	byKey := map[string]*premierPair{}
	var order []string
	for i, members := range sets {
		title, side := words.opening(setNames[i])
		if side == "" {
			continue
		}
		// The grade of a set is the quality most of its pieces have; a set none
		// of whose pieces the client knows is not in the game.
		quality := map[int]int{}
		sold := false
		for _, id := range members {
			if r, ok := sparse[id]; ok {
				quality[r.num("OverallQualityID")]++
			}
			sold = sold || hall[id]
		}
		rare, epic := quality[3] > quality[4], quality[4] > quality[3]
		if !epic && !(rare && sold) {
			continue
		}
		key := side + "/" + strings.TrimPrefix(setNames[i], title+"'s ")
		pair := byKey[key]
		if pair == nil {
			pair = &premierPair{Key: key, Side: side}
			byKey[key] = pair
			order = append(order, key)
		}
		switch {
		case rare && pair.Rare == nil:
			pair.Rare = members
		case epic && pair.Epic == nil:
			pair.Epic = members
		default:
			notes = append(notes, fmt.Sprintf("the client's ItemSet table has more than one set %q of one grade for %s; the first is used", setNames[i], sideName[side]))
		}
	}
	for _, key := range order {
		pair := byKey[key]
		if pair.Rare == nil {
			continue // an epic set with no rare set on sale: not a Premier pair
		}
		if pair.Epic == nil {
			notes = append(notes, fmt.Sprintf("the rare set %q of the client's ItemSet table has no epic set of the same name", key))
		}
		pairs = append(pairs, pair)
	}

	// The word the names of a pair's pieces share, apart from the words that
	// every pair's pieces share ("Premier").
	shared := make([]map[string]bool, len(pairs))
	for i, pair := range pairs {
		for _, id := range slices.Concat(pair.Rare, pair.Epic) {
			r, ok := sparse[id]
			if !ok {
				continue
			}
			in := map[string]bool{}
			for _, word := range words.strip(r["Display_lang"]) {
				in[word] = true
			}
			if shared[i] == nil {
				shared[i] = in
				continue
			}
			for word := range shared[i] {
				if !in[word] {
					delete(shared[i], word)
				}
			}
		}
	}
	for i, pair := range pairs {
		var own []string
		for word := range shared[i] {
			everywhere := len(pairs) > 1
			for _, other := range shared {
				everywhere = everywhere && other[word]
			}
			switch {
			case !everywhere:
				own = append(own, word)
			case i == 0:
				every = append(every, word)
			}
		}
		if len(own) == 1 {
			pair.Word = own[0]
		} else {
			notes = append(notes, fmt.Sprintf("the pieces of the set pair %q share %d words of their own, not one: its wrist and waist pieces cannot be told", pair.Key, len(own)))
		}
	}
	for i, pair := range pairs {
		for _, other := range pairs[:i] {
			if pair.Word != "" && pair.Word == other.Word && pair.Side == other.Side {
				notes = append(notes, fmt.Sprintf("the set pairs %q and %q share the word %q: their wrist and waist pieces cannot be told apart", other.Key, pair.Key, pair.Word))
				pair.Word = ""
			}
		}
	}
	slices.Sort(every)
	return pairs, every, notes
}

// The inventory types of the pieces a Premier set does not hold.
const (
	invWaist = 6
	invWrist = 9
)

// loosePieces finds, in the client's item table, the pieces of the pairs that
// are not members of their sets (wrist and waist): armor of those two slots
// for the pair's classes whose name carries the words every pair shares and the pair's own
// word. A rare piece is one the halls sell; an epic piece carries a rank title
// of the pair's side. base is the client's Item table.
func loosePieces(pairs []*premierPair, every []string, words *sideWords, sparse, base map[int]row, hall map[int]bool) map[int]*seen {
	member := map[int]bool{}
	classes := map[string]string{} // pair -> the class mask of its pieces
	for _, pair := range pairs {
		for _, id := range slices.Concat(pair.Rare, pair.Epic) {
			member[id] = true
			if r, ok := sparse[id]; ok && classes[pair.Key] == "" {
				classes[pair.Key] = r["AllowableClass"]
			}
		}
	}
	out := map[int]*seen{}
	for _, id := range sortedInts(sparse) {
		r := sparse[id]
		quality, inv := r.num("OverallQualityID"), r.num("InventoryType")
		if member[id] || base[id].num("ClassID") != 4 || (quality != 3 && quality != 4) || r.num("AllowableClass") <= 0 ||
			(inv != invWaist && inv != invWrist) {
			continue
		}
		name := words.strip(r["Display_lang"])
		whole := true
		for _, word := range every {
			whole = whole && slices.Contains(name, word)
		}
		if !whole {
			continue
		}
		titled := words.of(r["Display_lang"])
		var fits []*premierPair
		for _, pair := range pairs {
			if pair.Word == "" || !slices.Contains(name, pair.Word) || classes[pair.Key] != r["AllowableClass"] {
				continue
			}
			if quality == 3 && titled == "" && hall[id] || quality == 4 && titled == pair.Side {
				fits = append(fits, pair)
			}
		}
		if len(fits) == 1 {
			grade := "rare"
			if quality == 4 {
				grade = "epic"
			}
			out[id] = &seen{ID: id, Group: fits[0].Key, Grade: grade}
		}
	}
	return out
}
