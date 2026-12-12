// builddata writes Warkit/Data.lua: every PvP reward item of
// WoW Forever with its source, cost and requirements.
//
// Sources, read on every run (no game client is downloaded):
//   - AllTheThings (MIT), .contrib/.db/forever: the battleground quests with
//     their rewards. Also the vendor items no client table lists, with their
//     battleground, and the side of an item where the client tables say
//     nothing. For everything else it is the check: each difference from the
//     tables, and from the honor prices of rules.go, is reported.
//   - wago.tools, product wowf, newest build: the client tables as CSV.
//     ItemSparse, Item and ItemExtendedCost for item facts, gold prices,
//     required standings and to check each cost against the client's own cost
//     rows; ItemSet for the Premier sets and which rare piece an epic one
//     upgrades (sets.go); the vendor tables of the appearance collection
//     (client.go) for what each vendor sells; ItemXItemEffect, ItemEffect,
//     SpellCastingRequirements and AreaGroupMember for the battleground an
//     item's spell is tied to.
//     RenownRewards for the PvP rank each kind of reward needs. Faction,
//     GlobalStrings and the same vendor tables for which vendor sells an item
//     and to which side (derive.go), UiMapAssignment and UiMap for where a
//     vendor stands; AllTheThings is compared and each difference reported.
//   - The DBCache file Raidbots collects for the build (hotfix.go): the
//     hotfix rows of ItemSparse, for items the client table has no row for or
//     an older row.
//   - Wowhead's WoW Forever item feed (wowhead.go): the facts of items that
//     have no row in either, or in the table when the hotfix file cannot be
//     read. With -check, also the PvP rank in each tooltip, to compare with
//     the client's.
//   - rules.go: the few hand-kept facts no source has in a form that can be
//     read (who the PvP vendors are and what kind of item each sells, what an
//     honor vendor item costs by quality, item level and slot, rewards of the
//     Gurubashi Arena, the tabard quests), and which items each rank reward
//     of the client's table stands for.
//
// Usage: go run . [-out path] [-cache dir] [-report] [-check]
package main

import (
	"encoding/csv"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strconv"
	"strings"
	"time"
)

const (
	wagoBase  = "https://wago.tools"
	product   = "wowf"
	attBase   = "https://raw.githubusercontent.com/ATTWoWAddon/AllTheThings/master/.contrib/.db/forever/"
	userAgent = "Warkit-builddata (+https://github.com/bonesoul/warkit)"
)

// ---------------------------------------------------------------- fetching --

var cacheDir string

// checkRanks: also look every PvP rank up on Wowhead and report differences,
// and with it the facts of every item asked about.
var checkRanks bool

// fetch returns the body of url. With -cache, a copy under the cache folder is
// used when present and written when not.
func fetch(name, address string) ([]byte, error) {
	var path string
	if cacheDir != "" {
		path = filepath.Join(cacheDir, filepath.FromSlash(name))
		if body, err := os.ReadFile(path); err == nil && len(body) > 0 {
			return body, nil
		}
	}
	var last error
	for attempt := 1; attempt <= 4; attempt++ {
		body, err := get(address)
		if err == nil {
			if path != "" {
				if err := os.MkdirAll(filepath.Dir(path), 0o755); err == nil {
					_ = os.WriteFile(path, body, 0o644)
				}
			}
			time.Sleep(500 * time.Millisecond) // one request at a time, politely
			return body, nil
		}
		last = err
		time.Sleep(time.Duration(attempt) * 2 * time.Second)
	}
	return nil, fmt.Errorf("fetch %s: %w", address, last)
}

func get(address string) ([]byte, error) {
	request, err := http.NewRequest(http.MethodGet, address, nil)
	if err != nil {
		return nil, err
	}
	request.Header.Set("User-Agent", userAgent)
	client := &http.Client{Timeout: 120 * time.Second}
	response, err := client.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("HTTP %d", response.StatusCode)
	}
	return io.ReadAll(response.Body)
}

// latestBuild returns the newest wowf build version known to wago.tools.
func latestBuild() (string, error) {
	body, err := fetch("wago/builds.json", wagoBase+"/api/builds")
	if err != nil {
		return "", err
	}
	var builds map[string][]struct {
		Version   string `json:"version"`
		CreatedAt string `json:"created_at"`
	}
	if err := json.Unmarshal(body, &builds); err != nil {
		return "", fmt.Errorf("build list: %w", err)
	}
	list := builds[product]
	if len(list) == 0 {
		return "", fmt.Errorf("build list has no %q product", product)
	}
	sort.Slice(list, func(a, b int) bool { return list[a].CreatedAt > list[b].CreatedAt })
	return list[0].Version, nil
}

type row map[string]string

func (r row) num(key string) int {
	value, _ := strconv.Atoi(strings.TrimSpace(r[key]))
	return value
}

// tables keeps what table has loaded, so a table read twice is fetched once.
var tables = map[string][]row{}

// table loads one client table as rows keyed by column name.
func table(build, name string) ([]row, error) {
	if rows, ok := tables[name]; ok {
		return rows, nil
	}
	body, err := fetch("wago/"+build+"/"+name+".csv", wagoBase+"/db2/"+name+"/csv?build="+url.QueryEscape(build))
	if err != nil {
		return nil, err
	}
	reader := csv.NewReader(strings.NewReader(string(body)))
	reader.LazyQuotes = true
	reader.FieldsPerRecord = -1
	records, err := reader.ReadAll()
	if err != nil {
		return nil, fmt.Errorf("%s: %w", name, err)
	}
	if len(records) < 2 {
		return nil, fmt.Errorf("%s: no rows", name)
	}
	header := records[0]
	rows := make([]row, 0, len(records)-1)
	for _, record := range records[1:] {
		r := make(row, len(header))
		for i, column := range header {
			if i < len(record) {
				r[column] = record[i]
			}
		}
		rows = append(rows, r)
	}
	tables[name] = rows
	return rows, nil
}

// ------------------------------------------------------------------- model --

type cost struct {
	Honor int
	Marks map[string]int // mark key -> count
	Other bool           // a cost part that is neither honor nor a mark
}

func (c *cost) empty() bool { return c == nil || (c.Honor == 0 && len(c.Marks) == 0) }

// key is a stable text form, used to compare costs.
func (c *cost) key() string {
	if c.empty() {
		return ""
	}
	parts := []string{strconv.Itoa(c.Honor)}
	for _, mark := range sortedKeys(c.Marks) {
		parts = append(parts, mark+"="+strconv.Itoa(c.Marks[mark]))
	}
	return strings.Join(parts, ",")
}

// seen is one place AllTheThings lists an item.
type seen struct {
	ID       int
	Name     string // from the comment after the item
	File     string // "" for the Premier gear file, else the battleground key
	Side     string // "H", "A" or ""
	Class    string // class token from a class section, or ""
	NPC      int    // vendor, when listed under one
	Quest    int    // quest, when listed as its reward
	Object   int    // the chest or other object it is found in
	Zone     bool   // from a zone's file, where only what is marked as PvP is read
	Group    string // class section and set number, to pair rare with epic
	Grade    string // "epic" or "rare" from the set comment
	Faction  int    // minReputation written on the item
	Standing int
	Cost     *cost
}

type vendor struct {
	Name, Side, Map string
	X, Y            float64
	BG              string
	Title, Kind     string // "Officer Accessories Quartermaster", and what that makes it: see vendorKinds
	Selects         []int  // items AllTheThings gives the vendor by a "select" line, not as entries of their own
}

type quest struct {
	Name, Side, BG string
	Faction        int
	Standing       int
}

type frame struct {
	indent   int
	side     string
	class    string
	section  string
	npc      int
	quest    int
	object   int
	pvp      bool // written inside pvp( ... )
	faction  int
	standing int
	group    string
	item     *seen
	vendor   *vendor
	questRef *quest
}

var (
	openRe    = regexp.MustCompile(`^(?:groups = )?([A-Za-z]+)\(([A-Za-z0-9_.]+)`)
	costRe    = regexp.MustCompile(`\{\s*"([ic])",\s*(\d+),\s*(\d+)\s*\}`)
	repRe     = regexp.MustCompile(`minReputation = \{\s*([A-Za-z0-9_]+),\s*([A-Z]+)\s*\}`)
	coordRe   = regexp.MustCompile(`coord = \{\s*([0-9.]+),\s*([0-9.]+),\s*MAP\.([A-Z0-9_]+)`)
	commentRe = regexp.MustCompile(`--\s*(.+?)\s*$`)
	setRe     = regexp.MustCompile(`^--\s*(Epic|Rare) set:`)
	// A vendor's whole one-line list of items that are entries elsewhere:
	//   sym = {{ "select", "itemID", 272589, 272578 }},
	// The longer forms, which also exclude items, are not read.
	selectRe = regexp.MustCompile(`^sym = \{\{\s*"select",\s*"itemID",((?:\s*\d+\s*,?)+)\}\},?$`)
	numberRe = regexp.MustCompile(`\d+`)
)

// parseATT reads one AllTheThings data file. The files are written one
// statement per line and indented with tabs, so a block is tracked by its
// indent: attributes sit one level deeper, the closing line at the same level.
//
// mode says how much of the file is read:
//   - "": all of it.
//   - "city": the file describes a whole city. Only its PvP vendors are read,
//     which their titles tell (vendorKinds), and of those only what the
//     vendors that sell a rank's accessories or mounts have.
//   - "pvp": the file describes a whole zone. Only the quests and objects
//     AllTheThings marks as PvP, by writing them inside pvp( ... ), are read.
func parseATT(text, bg, mode string, vendors map[int]*vendor, quests map[int]*quest) []*seen {
	city := mode == "city"
	var out []*seen
	var stack []*frame
	sections := 0
	setNumber := 0

	inherit := func() frame {
		var f frame
		for _, s := range stack {
			if s.side != "" {
				f.side = s.side
			}
			if s.class != "" {
				f.class = s.class
			}
			if s.section != "" {
				f.section = s.section
			}
			if s.npc != 0 {
				f.npc = s.npc
			}
			if s.quest != 0 {
				f.quest = s.quest
			}
			if s.object != 0 {
				f.object = s.object
			}
			if s.pvp {
				f.pvp = true
			}
			if s.faction != 0 {
				f.faction, f.standing = s.faction, s.standing
			}
			if s.group != "" {
				f.group = s.group
			}
		}
		return f
	}

	grade := ""
	for _, raw := range strings.Split(strings.ReplaceAll(text, "\r", ""), "\n") {
		indent := len(raw) - len(strings.TrimLeft(raw, "\t"))
		line := strings.TrimSpace(raw)
		if line == "" {
			continue
		}
		if m := setRe.FindStringSubmatch(line); m != nil {
			grade = strings.ToLower(m[1])
			if grade == "epic" {
				setNumber++
			}
			continue
		}
		if strings.HasPrefix(line, "--") {
			continue
		}
		for len(stack) > 0 && stack[len(stack)-1].indent >= indent {
			stack = stack[:len(stack)-1]
		}
		var top *frame
		if len(stack) > 0 {
			top = stack[len(stack)-1]
		}

		wrapped := strings.HasPrefix(line, "pvp(")
		if m := openRe.FindStringSubmatch(strings.TrimPrefix(line, "pvp(")); m != nil {
			kind, arg := m[1], m[2]
			opens := strings.HasSuffix(strings.TrimSpace(stripComment(line)), "{")
			ctx := inherit()
			f := &frame{indent: indent, pvp: wrapped}
			marked := mode != "pvp" || wrapped || ctx.pvp
			number, numeric := 0, false
			if n, err := strconv.Atoi(arg); err == nil {
				number, numeric = n, true
			}
			comment := ""
			if c := commentRe.FindStringSubmatch(line); c != nil {
				comment = c[1]
			}
			switch kind {
			case "n":
				if numeric {
					title := vendorTitle(comment)
					kind := vendorKind(title, bg)
					if ctx.section == "VENDORS" && mode != "pvp" && (!city || kind != "") {
						f.npc = number
						f.vendor = &vendor{Name: vendorName(comment), BG: bg, Title: title, Kind: kind}
						vendors[number] = f.vendor
					} else {
						f.section = "NPC" // a creature, not a vendor: its items are drops
					}
				} else {
					f.section = arg
					if arg == "FACTION_HEADER_HORDE" {
						f.side = "H"
					} else if arg == "FACTION_HEADER_ALLIANCE" {
						f.side = "A"
					}
				}
			case "cl":
				sections++
				f.class = arg
				f.group = "c" + strconv.Itoa(sections)
				grade = ""
			case "q":
				if numeric && !city && marked {
					f.quest = number
					f.questRef = &quest{Name: questName(comment), BG: bg}
					quests[number] = f.questRef
				}
			case "o":
				if numeric && mode == "pvp" && marked {
					f.object = number
				}
			case "objective":
				f.section = "OBJECTIVE"
			case "i":
				if numeric {
					item := &seen{ID: number, Name: itemName(comment), File: bg, Side: ctx.side, Class: ctx.class, NPC: ctx.npc,
						Quest: ctx.quest, Object: ctx.object, Zone: mode == "pvp", Faction: ctx.faction, Standing: ctx.standing}
					if ctx.group != "" && grade != "" {
						item.Group = ctx.group + "s" + strconv.Itoa(setNumber)
						item.Grade = grade
					}
					keep := bg == "" || ctx.npc != 0 || (ctx.quest != 0 && ctx.section != "OBJECTIVE")
					if ctx.section == "NPC" {
						keep = false
					}
					if mode == "pvp" {
						keep = ctx.pvp && (ctx.object != 0 || (ctx.quest != 0 && ctx.section != "OBJECTIVE"))
					}
					if city {
						v := vendors[ctx.npc]
						keep = v != nil && v.Kind != "hall" // a hall's armor and weapons are in the file of the Premier gear
					}
					if keep {
						out = append(out, item)
					}
					f.item = item
				}
			}
			applyAttributes(line, f)
			if opens {
				stack = append(stack, f)
			}
			continue
		}

		if top != nil {
			applyAttributes(line, top)
		}
	}
	return out
}

// applyAttributes reads the attributes written on one line into a block.
func applyAttributes(line string, f *frame) {
	code := stripComment(line)
	if strings.Contains(code, "HORDE_ONLY") && strings.Contains(code, "races") {
		f.side = "H"
	} else if strings.Contains(code, "ALLIANCE_ONLY") && strings.Contains(code, "races") {
		f.side = "A"
	}
	if m := repRe.FindStringSubmatch(code); m != nil {
		faction, err := strconv.Atoi(m[1])
		if err != nil {
			faction = attFactions[m[1]]
		}
		f.faction, f.standing = faction, standingIDs[m[2]]
	}
	if f.vendor != nil {
		if m := selectRe.FindStringSubmatch(strings.TrimSpace(code)); m != nil {
			for _, n := range numberRe.FindAllString(m[1], -1) {
				id, _ := strconv.Atoi(n)
				f.vendor.Selects = append(f.vendor.Selects, id)
			}
		}
		if f.side != "" {
			f.vendor.Side = f.side
		}
		if m := coordRe.FindStringSubmatch(code); m != nil {
			f.vendor.X, _ = strconv.ParseFloat(m[1], 64)
			f.vendor.Y, _ = strconv.ParseFloat(m[2], 64)
			f.vendor.Map = m[3]
		}
	}
	if f.questRef != nil {
		if f.side != "" {
			f.questRef.Side = f.side
		}
		if f.faction != 0 {
			f.questRef.Faction, f.questRef.Standing = f.faction, f.standing
		}
	}
	if f.item != nil {
		if f.side != "" {
			f.item.Side = f.side
		}
		if f.faction != 0 {
			f.item.Faction, f.item.Standing = f.faction, f.standing
		}
		for _, m := range costRe.FindAllStringSubmatch(code, -1) {
			id, _ := strconv.Atoi(m[2])
			count, _ := strconv.Atoi(m[3])
			if f.item.Cost == nil {
				f.item.Cost = &cost{Marks: map[string]int{}}
			}
			switch {
			case m[1] == "c" && id == honorCurrency:
				f.item.Cost.Honor = count
			case m[1] == "i" && markKeys[id] != "":
				f.item.Cost.Marks[markKeys[id]] = count
			default:
				f.item.Cost.Other = true
			}
		}
	}
}

func stripComment(line string) string {
	if i := strings.Index(line, "--"); i >= 0 {
		return line[:i]
	}
	return line
}

// vendorName drops the "<Title>" part of "Kelm Hargunth <Warsong Supply Officer>".
// A vendor's comment in AllTheThings: "Brave Stonehide <Officer Accessories
// Quartermaster>". Where a later version of the game renamed the vendor, the
// comment gives both, the first game's last: "Jorek Ironside <...> [CATA+] /
// Jekyll Flandring <...>".
func vendorComment(comment string) string {
	if i := strings.LastIndex(comment, " / "); i >= 0 {
		comment = comment[i+3:]
	}
	return comment
}

func vendorName(comment string) string {
	comment = vendorComment(comment)
	if i := strings.Index(comment, "<"); i > 0 {
		comment = comment[:i]
	}
	return strings.TrimSpace(comment)
}

func vendorTitle(comment string) string {
	comment = vendorComment(comment)
	i, j := strings.Index(comment, "<"), strings.LastIndex(comment, ">")
	if i < 0 || j < i {
		return ""
	}
	return strings.TrimSpace(comment[i+1 : j])
}

// vendorKind says what a vendor is, from the battleground of its file or
// from its title.
func vendorKind(title, bg string) string {
	if bg != "" {
		return "bg"
	}
	for _, k := range vendorKinds {
		if strings.Contains(title, k.Word) {
			return k.Kind
		}
	}
	return ""
}

// itemName drops a trailing note in square brackets.
func itemName(comment string) string {
	if i := strings.Index(comment, "["); i > 0 {
		comment = comment[:i]
	}
	return strings.TrimSpace(comment)
}

// questName drops a trailing "(Horde)" or "(Alliance)".
func questName(comment string) string {
	for _, suffix := range []string{"(Horde)", "(Alliance)"} {
		comment = strings.TrimSuffix(strings.TrimSpace(comment), suffix)
	}
	return strings.TrimSpace(comment)
}

// ------------------------------------------------------------------ output --

type item struct {
	ID       int
	Name     string
	Quality  int
	ItemLvl  int
	ReqLvl   int
	Inv      int
	Classes  []string
	Armor    string
	Kind     string // "mount", or "" for anything else
	Side     string
	Source   string // honor, upgrade, seal, rep, quest, chest
	BG       string
	Honor    int
	Marks    map[string]int
	Gold     int
	Rank     int
	Faction  int
	Standing int
	NPC      int
	Quest    int
	Quests   []int // every quest that rewards it (one per side, usually)
	Chest    int   // chest: the item it is found in
	Arena    bool  // a reward of the Gurubashi Arena: its chest's, or its quest's
	From     int   // upgrade: the rare piece
	Seal     int   // upgrade: the seal
	Slot     int   // seal: inventory type it upgrades
	Mirrored bool
	Checked  bool // the honor and mark cost matches a row of the client's cost table

	// Sold to both sides: the vendor and the faction of each side, keyed "H"
	// and "A". They take the place of NPC and Faction in the data file.
	NPCs     map[string]int
	Factions map[string]int

	// Facts the side and vendor rules read; not written to the data file.
	SeenNPCs    []int // every vendor AllTheThings lists it under
	Reps        []rep // what AllTheThings writes about the standing it needs, once for each place it lists it
	OwnStanding int   // the standing its own row asks for, counted as the game does; 0 for none
	NeedFaction int   // the faction the item itself needs standing with
	Races       int   // the races it allows, as the client's mask; 0 when not known
	Buy         int   // its gold price at a vendor
}

// rep is one place AllTheThings lists a battleground item: the side, and the
// faction and standing written there (0 when none is).
type rep struct {
	Side              string
	Faction, Standing int
}

func main() {
	out := flag.String("out", filepath.FromSlash("../../Warkit/Data.lua"), "file to write")
	flag.StringVar(&cacheDir, "cache", "", "folder to keep downloads in (reused when present)")
	report := flag.Bool("report", false, "print coverage and warnings")
	flag.BoolVar(&checkRanks, "check", false, "compare every PvP rank with the one in Wowhead's tooltip, and those items' facts with Wowhead's")
	flag.Parse()

	if err := run(*out, *report); err != nil {
		fmt.Fprintln(os.Stderr, "builddata:", err)
		os.Exit(1)
	}
}

func run(out string, report bool) error {
	build, err := latestBuild()
	if err != nil {
		return err
	}
	sparseRows, err := table(build, "ItemSparse")
	if err != nil {
		return err
	}
	itemRows, err := table(build, "Item")
	if err != nil {
		return err
	}
	costRows, err := table(build, "ItemExtendedCost")
	if err != nil {
		return err
	}
	var warnings []string
	warn := func(format string, args ...any) { warnings = append(warnings, fmt.Sprintf(format, args...)) }
	// An item this run cannot vouch for is left out of the data file, and the
	// run goes on. skipped holds why, by item id.
	skipped := map[int][]string{}
	skipNames := map[int]string{}
	skip := func(id int, format string, args ...any) {
		if why := fmt.Sprintf(format, args...); !slices.Contains(skipped[id], why) {
			skipped[id] = append(skipped[id], why)
		}
	}
	unanswered := map[int]bool{} // items Wowhead gave no answer for in this run

	sparse := map[int]row{}
	for _, r := range sparseRows {
		sparse[r.num("ID")] = r
	}
	// Hotfix rows: what the server sent the client after its tables were
	// built. They fill in the items the table has no row for, and stand in
	// place of the rows they change. Without the file the run goes on, and
	// such items are asked of Wowhead.
	hotfixed := map[int]bool{}    // items whose row is a hotfix row alone
	changed := map[int][]string{} // item -> what a hotfix row changes in its table row
	hotfixRead, hotfixLeft := 0, &hotfixSkipped{}
	if hot, skipped, err := clientHotfixes(build); err != nil {
		warn("the hotfix rows of the item table could not be read (%v); items without a table row are asked of Wowhead", err)
	} else {
		same, both := 0, 0
		for id, r := range hot {
			if old, ok := sparse[id]; ok {
				both++
				if old["Display_lang"] == r["Display_lang"] {
					same++
				}
			}
		}
		if both > 0 && same*10 < both*9 {
			warn("the hotfix rows of the item table name %d of %d known items differently; they are not used", both-same, both)
		} else {
			hotfixRead, hotfixLeft = len(hot), skipped
			floats := map[string]bool{}
			for _, f := range itemSparseLayout {
				if f.Kind == 'f' {
					floats[f.Name] = true
					for i := 0; i < f.Count; i++ {
						floats[f.Name+"_"+strconv.Itoa(i)] = true
					}
				}
			}
			for _, id := range sortedInts(hot) {
				r, old := hot[id], sparse[id]
				if old == nil {
					sparse[id], hotfixed[id] = r, true
					continue
				}
				// A changed row keeps the table's own text for what did not
				// change, so that it still compares equal with other rows.
				merged := make(row, len(old))
				for column, value := range old {
					merged[column] = value
				}
				for column, value := range r {
					was, ok := old[column]
					if !ok || was == value {
						continue
					}
					if floats[column] {
						a, _ := strconv.ParseFloat(was, 32)
						b, _ := strconv.ParseFloat(value, 32)
						if math.Abs(a-b) <= 1e-4*math.Max(1, math.Abs(b)) {
							continue
						}
					}
					merged[column] = value
					changed[id] = append(changed[id], fmt.Sprintf("%s from %q to %q", column, was, value))
				}
				sparse[id] = merged
			}
		}
	}
	base := map[int]row{}
	for _, r := range itemRows {
		base[r.num("ID")] = r
	}

	// Every honor and mark price the client knows, as cost keys.
	clientCosts := map[string]bool{}
	for _, r := range costRows {
		if price, honor := honorRow(r); honor && price != "" {
			clientCosts[price] = true
		}
	}

	vendors := map[int]*vendor{}
	quests := map[int]*quest{}
	var all []*seen
	for _, file := range attFiles {
		body, err := fetch("att/"+file.Path, attBase+strings.ReplaceAll(file.Path, " ", "%20"))
		if err != nil {
			return err
		}
		found := parseATT(string(body), file.BG, file.Mode, vendors, quests)
		if len(found) == 0 {
			return fmt.Errorf("%s: no items found; the file layout may have changed", file.Path)
		}
		all = append(all, found...)
	}
	// The PvP vendors, as AllTheThings names them: the halls' first, then the
	// battlegrounds' in the order of their files, the Horde's before the
	// Alliance's. Where two vendors of a side sell the same, the first is named.
	pvpVendors = nil
	for _, npc := range sortedInts(vendors) {
		if v := vendors[npc]; v.Kind != "" {
			pvpVendors = append(pvpVendors, pvpVendor{npc, v.Name, v.Side, v.Kind, v.BG})
		}
	}
	vendorRank := func(v pvpVendor) int {
		rank := map[string]int{"H": 0, "A": 100}[v.Side] + map[string]int{"hall": 0, "officer": 10, "mounts": 20}[v.Kind]
		if v.Kind == "bg" {
			rank = 1000 + map[string]int{"H": 0, "A": 1}[v.Side]
			for i, file := range attFiles {
				if file.BG == v.BG {
					rank += 10 * i
				}
			}
		}
		return rank
	}
	sort.SliceStable(pvpVendors, func(i, j int) bool { return vendorRank(pvpVendors[i]) < vendorRank(pvpVendors[j]) })
	for _, kind := range []string{"hall", "officer", "mounts", "bg"} {
		for _, side := range []string{"H", "A"} {
			if !slices.ContainsFunc(pvpVendors, func(v pvpVendor) bool { return v.Kind == kind && v.Side == side }) {
				warn("AllTheThings names no vendor of the kind %q for %s: its files may have changed, and the items of such a vendor may be missing", kind, sideName[side])
			}
		}
	}

	items := map[int]*item{}
	missing := map[int]bool{}  // items with no row in the client table: facts from Wowhead
	groupOf := map[int]*seen{} // Premier armor: where the item sits in its class section
	var web wowhead

	// factsOf returns an item's facts: its row of the client table or of the
	// hotfix file, or for an item neither has a row for, what Wowhead says.
	// When Wowhead does not know it either, nothing says what the item is:
	// ok is false, and the item is left out.
	factsOf := func(id int) (facts row, ok bool, err error) {
		if facts, ok = sparse[id]; ok {
			return facts, true, nil
		}
		if unanswered[id] {
			return nil, false, nil
		}
		found, err := web.item(id)
		if err != nil {
			unanswered[id] = true
			warn("item %d has no row in the client table, and Wowhead gave no answer for it (%v): it is not built in this run", id, err)
			return nil, false, nil
		}
		if !found.Found {
			return nil, false, nil
		}
		missing[id] = true
		return found.row(), true, nil
	}
	// newItem makes an item from its facts.
	newItem := func(id int, facts row, side, bg string) *item {
		it := &item{ID: id, Name: facts["Display_lang"], Quality: facts.num("OverallQualityID"),
			ItemLvl: facts.num("ItemLevel"), ReqLvl: facts.num("RequiredLevel"), Inv: facts.num("InventoryType"),
			Side: side, BG: bg, NeedFaction: facts.num("MinFactionID"), Races: facts.num("AllowableRace_0"),
			Buy: facts.num("BuyPrice")}
		if standing := facts.num("MinReputation"); standing > 0 {
			it.OwnStanding = standing + 1 // the table counts from 0 (Hated), the game from 1
		}
		if it.Inv == 20 {
			it.Inv = 5 // robes are chest pieces
		}
		if mask := facts.num("AllowableClass"); mask > 0 {
			for _, c := range classBits {
				if mask&c.Bit != 0 {
					it.Classes = append(it.Classes, c.Name)
				}
			}
		}
		if b, ok := base[id]; ok && b.num("ClassID") == 4 {
			it.Armor = armorTypes[b.num("SubclassID")]
		}
		if b, ok := base[id]; ok && b.num("ClassID") == 15 && b.num("SubclassID") == 5 {
			it.Kind = "mount"
		}
		return it
	}
	// standingOf writes the standing an item itself needs, from its facts.
	standingOf := func(it *item, facts row, bg string) {
		if standing := facts.num("MinReputation"); standing > 0 && it.Standing == 0 {
			it.Standing = standing + 1 // table counts from 0 (Hated), the game from 1
			it.Faction = facts.num("MinFactionID")
		}
		if it.Faction == 0 && it.Standing != 0 && it.Side != "" {
			it.Faction = bgFactions[bg][it.Side]
		}
	}

	dropped := map[int]bool{}

	// The item list starts from the client tables: the pieces of the Premier
	// sets (ItemSet) and everything the vendor tables say a PvP vendor sells.
	// AllTheThings adds what the tables do not list, and is compared for the
	// rest.
	sets, setNames, err := clientSets(build)
	if err != nil {
		return err
	}
	stock, err := clientStock(build)
	if err != nil {
		return err
	}
	words, err := clientSideWords(build)
	if err != nil {
		return err
	}
	listedBy := map[int]string{} // item -> the client table that lists it
	addListed := func(id int, source, bg, by string) error {
		if items[id] != nil || skipItems[id] != "" || dropped[id] {
			return nil
		}
		facts, known, err := factsOf(id)
		if err != nil {
			return err
		}
		if !known {
			if !unanswered[id] {
				warn("item %d is listed by the client's %s but has no facts in the client table or on Wowhead; left out", id, by)
			}
			dropped[id] = true
			return nil
		}
		it := newItem(id, facts, "", bg)
		it.Source = source
		if source == "rep" {
			it.Gold = facts.num("BuyPrice")
		}
		items[id], listedBy[id] = it, by
		return nil
	}
	hall := map[int]bool{}
	for _, v := range pvpVendors {
		if v.Kind == "hall" {
			for id := range stock[v.ID] {
				hall[id] = true
			}
		}
	}
	pairs, every, notes := premierPairs(sets, setNames, words, sparse, hall)
	for _, note := range notes {
		warn("%s", note)
	}
	for _, pair := range pairs {
		for _, part := range []struct {
			Grade   string
			Members []int
		}{{"rare", pair.Rare}, {"epic", pair.Epic}} {
			var classes []string
			for _, id := range part.Members {
				if err := addListed(id, "honor", "", "ItemSet table"); err != nil {
					return err
				}
				if it := items[id]; it != nil {
					groupOf[id] = &seen{ID: id, Group: pair.Key, Grade: part.Grade}
					if classes == nil && len(it.Classes) > 0 {
						classes = it.Classes
					}
				}
			}
			// A piece the client's item table has no class for takes its set-mates'.
			for _, id := range part.Members {
				if it := items[id]; it != nil && len(it.Classes) == 0 {
					it.Classes = classes
				}
			}
		}
	}
	// The wrist and waist pieces of the pairs are members of no set: the
	// client's item table has them by name.
	loose := loosePieces(pairs, every, words, sparse, base, hall)
	for _, id := range sortedInts(loose) {
		if err := addListed(id, "honor", "", "item table, by the name of its set"); err != nil {
			return err
		}
		if items[id] != nil {
			groupOf[id] = loose[id]
		}
	}
	for _, v := range pvpVendors {
		source := "honor"
		if v.Kind == "bg" {
			source = "rep"
		}
		for _, id := range sortedInts(stock[v.ID]) {
			if err := addListed(id, source, v.BG, "vendor tables"); err != nil {
				return err
			}
		}
	}
	// Gear that needs standing with a battleground's faction and has a gold
	// price is sold by that battleground's supply officer. The rule is kept
	// to rare and epic gear: the table also holds a few common items of these
	// factions that no vendor sells.
	factionBG := map[int]string{}
	for bg, factions := range bgFactions {
		for _, faction := range factions {
			factionBG[faction] = bg
		}
	}
	for _, id := range sortedInts(sparse) {
		r := sparse[id]
		bg := factionBG[r.num("MinFactionID")]
		quality := r.num("OverallQualityID")
		if bg == "" || r.num("BuyPrice") <= 0 || r.num("InventoryType") <= 0 || (quality != 3 && quality != 4) {
			continue
		}
		if err := addListed(id, "rep", bg, "item table, by the faction it needs"); err != nil {
			return err
		}
	}
	// Battleground items that come in a form for each side (twinSides).
	factionNames, err := clientFactionNames(build)
	if err != nil {
		return err
	}
	twins := twinSides(sparse, stock, factionNames)
	twinsByWords := twinSides(sparse, stock, nil) // without the factions' names, to see what those decide
	for _, id := range sortedInts(twins) {
		if err := addListed(id, "rep", twins[id].BG, "item table, by its other side's twin"); err != nil {
			return err
		}
	}

	attSeen := map[int]bool{}   // items AllTheThings lists
	attGroup := map[int]*seen{} // Premier armor: where AllTheThings puts the item in its class section
	foundIn := map[int][]int{}  // chest or other object -> the items AllTheThings lists in it
	for _, s := range all {
		if skipItems[s.ID] != "" || dropped[s.ID] {
			continue
		}
		facts, known, err := factsOf(s.ID)
		if err != nil {
			return err
		}
		if !known {
			if !unanswered[s.ID] {
				warn("item %d %q is in AllTheThings but not in the client table or on Wowhead; left out", s.ID, s.Name)
			}
			dropped[s.ID] = true
			continue
		}
		it := items[s.ID]
		switch {
		case it == nil:
			it = newItem(s.ID, facts, s.Side, s.File)
			items[s.ID] = it
		case !attSeen[s.ID]:
			it.Side = s.Side // AllTheThings' word, until the tables are asked below
		case it.Side != s.Side:
			it.Side = "" // sold to both sides
		}
		attSeen[s.ID] = true
		if len(it.Classes) == 0 && s.Class != "" {
			it.Classes = []string{s.Class}
		}
		was := it.Source
		if by := listedBy[s.ID]; by != "" && it.Source == "rep" && s.NPC != 0 && s.File != it.BG {
			warn("item %d %q: its vendor in the client's %s is of battleground %q, AllTheThings lists it under %q; the vendor's is used", s.ID, it.Name, by, it.BG, s.File)
		}
		switch {
		case s.Object != 0:
			it.Source, it.Arena = "chest", true
			if !slices.Contains(foundIn[s.Object], s.ID) {
				foundIn[s.Object] = append(foundIn[s.Object], s.ID)
			}
		case s.Zone && s.Quest != 0 && it.Source == "":
			it.Source, it.Quest, it.Arena = "quest", s.Quest, true
			it.Quests = []int{s.Quest}
		case s.Zone:
		case s.File == "":
			it.Source = "honor"
			if s.NPC != 0 {
				// An officer accessory or a mount, with a gold price of its own.
				it.NPC, it.Gold = s.NPC, facts.num("BuyPrice")
				it.SeenNPCs = append(it.SeenNPCs, s.NPC)
			}
			if s.Group != "" {
				attGroup[s.ID] = s
			}
			if !s.Cost.empty() {
				it.Honor, it.Marks = s.Cost.Honor, s.Cost.Marks
			}
		case s.NPC != 0:
			it.Source, it.NPC = "rep", s.NPC
			it.SeenNPCs = append(it.SeenNPCs, s.NPC)
		case s.Quest != 0 && it.Source == "":
			it.Source, it.Quest = "quest", s.Quest
			it.Quests = []int{s.Quest}
		case s.Quest != 0 && it.Source == "quest" && !slices.Contains(it.Quests, s.Quest):
			it.Quests = append(it.Quests, s.Quest)
		}
		if by := listedBy[s.ID]; by != "" && it.Source != was {
			warn("item %d %q: the client's %s make it a %s item, AllTheThings a %s item; the client tables are used", s.ID, it.Name, by, was, it.Source)
			it.Source = was
		}
		switch it.Source {
		case "quest":
			// A quest reward: the standing is the quest's, as AllTheThings
			// writes it, or the item's own.
			if s.Faction != 0 && it.Faction == 0 {
				it.Faction, it.Standing = s.Faction, s.Standing
			}
			standingOf(it, facts, s.File)
		case "rep":
			// A vendor's item: its standing and faction are settled below,
			// from its own row. What AllTheThings writes is kept to compare.
			if s.NPC != 0 {
				it.Reps = append(it.Reps, rep{s.Side, s.Faction, s.Standing})
			}
			it.Gold = facts.num("BuyPrice")
		}
	}

	// What a chest holds, as AllTheThings lists it: its gear, and the bag the
	// gear comes in, which is the one thing among them that is not worn. The
	// gear names the bag; the bag itself is no reward.
	for _, object := range sortedInts(foundIn) {
		bag := 0
		for _, id := range foundIn[object] {
			if items[id].Inv == 0 {
				if bag != 0 {
					warn("AllTheThings lists more than one thing that is not worn in object %d (items %d and %d): which is the bag is not known", object, bag, id)
				}
				bag = id
			}
		}
		for _, id := range foundIn[object] {
			if id == bag {
				delete(items, id)
			} else {
				items[id].Chest = bag
			}
		}
	}

	// A worn item that needs standing with a battleground's faction, and that
	// neither a client table nor AllTheThings lists: Wowhead is asked where
	// it comes from. A quest makes it that quest's reward, a vendor an item
	// of the battleground's vendors; with neither it is left out.
	wowheadQuests := map[int][]int{} // quest -> the items Wowhead alone gives it to
	wowheadMade := map[int]bool{}    // quests the data has from Wowhead alone
	fromWowheadQuest := 0
	for _, id := range sortedInts(sparse) {
		r := sparse[id]
		faction := r.num("MinFactionID")
		bg := factionBG[faction]
		if bg == "" || r.num("InventoryType") == 0 || items[id] != nil || skipItems[id] != "" || dropped[id] {
			continue
		}
		side := "A"
		if bgFactions[bg]["H"] == faction {
			side = "H"
		}
		found, err := web.item(id)
		if err != nil {
			unanswered[id] = true
			warn("item %d %q needs standing with a faction of battleground %q and is listed nowhere; Wowhead gave no answer about it (%v): it is not built in this run", id, r["Display_lang"], bg, err)
			continue
		}
		switch {
		case found.Found && found.Quest != 0 && quests[found.Quest] != nil && (quests[found.Quest].Side != side || quests[found.Quest].BG != bg):
			// One quest cannot be the quest of this side and of the other: none
			// of the items Wowhead gives it to can be vouched for.
			q := quests[found.Quest]
			skipNames[id] = r["Display_lang"]
			skip(id, "Wowhead names quest %d for it, which the data has as a quest of %s in battleground %q; the item is of %s in %q",
				found.Quest, sideName[q.Side], q.BG, sideName[side], bg)
			for _, other := range wowheadQuests[found.Quest] {
				skip(other, "Wowhead names quest %d for it and for item %d, which is of %s in %q", found.Quest, id, sideName[side], bg)
			}
			if wowheadMade[found.Quest] {
				delete(quests, found.Quest)
			}
		case found.Found && found.Quest != 0:
			it := newItem(id, r, side, bg)
			it.Source, it.Quest, it.Quests = "quest", found.Quest, []int{found.Quest}
			standingOf(it, r, bg)
			if quests[found.Quest] == nil {
				quests[found.Quest] = &quest{Name: found.QuestName, Side: side, BG: bg, Faction: it.Faction, Standing: it.Standing}
				wowheadMade[found.Quest] = true
			}
			wowheadQuests[found.Quest] = append(wowheadQuests[found.Quest], id)
			items[id] = it
			fromWowheadQuest++
		case found.Found && found.Vendor != 0:
			if err := addListed(id, "rep", bg, "item table, by the faction it needs, and Wowhead names its vendor"); err != nil {
				return err
			}
		default:
			warn("item %d %q needs standing with a faction of battleground %q; no client table and not AllTheThings lists it, and Wowhead names no quest or vendor for it: left out",
				id, r["Display_lang"], bg)
		}
	}

	// Quest rewards that are not gear (tokens, consumables) are left out.
	for id, it := range items {
		if it.Source == "quest" && it.Inv == 0 {
			delete(items, id)
		}
	}

	// The PvP rank of each kind of reward, from the client's RenownRewards table.
	ranks, unknownRewards, err := clientRanks(build)
	if err != nil {
		return err
	}
	for _, what := range unknownRewards {
		warn("the client's rank reward %q matches no word of rules.go: its items get no rank", what)
	}

	// Which vendor sells an item, and to which side: the client tables are
	// asked first, then the rules of rules.go. AllTheThings' word stands where
	// neither says anything, and is compared where they do: each difference
	// is reported.
	factionSide, err := clientFactionSides(build)
	if err != nil {
		return err
	}
	listed := map[int]int{} // vendor -> index in pvpVendors
	for i, v := range pvpVendors {
		listed[v.ID] = i
	}
	spellBG, err := clientSpellAreas(build)
	if err != nil {
		return err
	}
	where := tableSides(items, factionSide, stock, sets, setNames, words, twins)
	for _, clash := range where.Clashes {
		warn("the client tables disagree on a side: %s; the first is used", clash)
	}
	sideWord := sideName
	sideBy := map[string]int{}
	sideFromATT := map[string]int{}
	vendorFromTables, vendorFromWowhead, vendorFromATT := 0, 0, 0
	bgFromTables, bgFromATT, bgFromSpells := 0, 0, 0
	vendorByFaction := 0
	standingOwn, standingATT := 0, 0
	// What AllTheThings' "select" lines give each vendor.
	attSelects := map[int][]int{} // item -> vendors
	for _, npc := range sortedInts(vendors) {
		for _, id := range vendors[npc].Selects {
			attSelects[id] = append(attSelects[id], npc)
		}
	}
	vendorSame, vendorUnnamed, vendorOther := 0, 0, 0
	// The battleground an item's spell is tied to, against the one the item
	// is listed under: a check on every item, quest rewards included.
	for _, id := range sortedItems(items) {
		if it := items[id]; spellBG[id] != "" && it.BG != "" && spellBG[id] != it.BG {
			warn("item %d %q is listed under battleground %q, its spell can be cast only in %q", id, it.Name, it.BG, spellBG[id])
		}
	}
	for _, id := range sortedItems(items) {
		it := items[id]
		if it.Source != "honor" && it.Source != "rep" {
			continue
		}
		if side, ok := where.Side[id]; ok {
			sideBy[where.How[id]]++
			if side != it.Side && attSeen[id] {
				warn("item %d %q: the client tables say it is sold to %s (by its %s), AllTheThings says %s; the client tables are used",
					id, it.Name, sideWord[side], where.How[id], sideWord[it.Side])
			}
			it.Side = side
		} else if s := groupOf[id]; s != nil && s.Grade == "epic" {
			sideFromATT["epic set pieces"]++
		} else if it.Inv == 0 && it.NPC == 0 && strings.Contains(it.Name, "Seal") {
			// A seal: sold to both sides, as the seal step below settles.
		} else if it.Source == "rep" {
			sideFromATT["battleground vendor items"]++
		} else {
			sideFromATT["honor vendor items"]++
		}
		// The battleground: the one of the vendor the client's tables list the
		// item at (set when the item was listed), or of the faction it needs.
		if it.Source == "rep" {
			fromTables, how := "", ""
			if listedBy[id] != "" {
				fromTables = it.BG
			} else if twin, ok := twins[id]; ok {
				fromTables, how = twin.BG, "its other side's twin"
			} else if it.NeedFaction != 0 {
				for _, bg := range sortedKeys(bgFactions) {
					if bgFactions[bg]["H"] == it.NeedFaction || bgFactions[bg]["A"] == it.NeedFaction {
						fromTables, how = bg, "the faction it needs"
					}
				}
			}
			if fromTables == "" && spellBG[id] != "" {
				fromTables, how = spellBG[id], "the only area its spell can be cast in"
				bgFromSpells++
			}
			switch {
			case fromTables == "":
				bgFromATT++
			case fromTables != it.BG:
				warn("item %d %q: by %s its battleground is %q, AllTheThings lists it under %q; the client tables are used", id, it.Name, how, fromTables, it.BG)
				it.BG = fromTables
				fallthrough
			default:
				bgFromTables++
			}
			// The standing it needs: its own row's. Where the row asks for
			// none, AllTheThings' is taken, when it writes one and the same
			// for every place. The faction is the row's, or for a row that
			// names none, the battleground's of the item's side.
			it.Standing, it.Faction = it.OwnStanding, 0
			if it.Standing != 0 {
				standingOwn++
			} else {
				for _, seen := range it.Reps {
					switch {
					case seen.Standing == 0 || seen.Standing == it.Standing:
					case it.Standing == 0:
						it.Standing = seen.Standing
					default:
						warn("item %d %q: AllTheThings writes standings %d and %d for it, and its own row asks for none; none is written", id, it.Name, it.Standing, seen.Standing)
						it.Standing = -1
					}
				}
				if it.Standing < 0 {
					it.Standing = 0
				}
				if it.Standing != 0 {
					standingATT++
				}
			}
			if it.Standing != 0 {
				it.Faction = it.NeedFaction
				if it.Faction == 0 && it.Side != "" {
					it.Faction = bgFactions[it.BG][it.Side]
				}
			}
		}
		found, source := where.Vendors[id], "the client's vendor tables say"
		if len(found) > 0 && !where.Stocked[id] {
			source = "by the faction it needs,"
		}
		if len(found) == 0 {
			// No client table names its vendor. AllTheThings' is taken: the
			// vendor it lists the item under, or one that has it in a
			// "select" line; then the one Wowhead names, when it was asked.
			was := it.NPC
			if it.NPC == 0 && len(attSelects[id]) > 0 {
				it.NPC = attSelects[id][0]
			}
			if it.NPC != 0 {
				vendorFromATT++
			} else if w := web.seen[id]; w != nil && w.Vendor != 0 {
				if _, known := listed[w.Vendor]; known {
					it.NPC = w.Vendor
					vendorFromWowhead++
				}
			}
			if was == 0 && it.NPC != 0 && it.Honor == 0 && len(it.Marks) == 0 {
				it.Gold = it.Buy
			}
			continue
		}
		switch {
		case slices.Contains(found, it.NPC):
			// Sold to both sides, an item has a vendor on each: AllTheThings'
			// choice among them is kept, the data file has room for one.
			vendorSame++
		case it.NPC == 0:
			if slices.Contains(attSelects[id], found[0]) {
				vendorSame++ // AllTheThings gives it to the same vendor, by a "select" line
			} else if len(attSelects[id]) > 0 {
				vendorOther++
				warn("item %d %q: %s %s sells it, AllTheThings gives it to vendor %d; AllTheThings is not followed",
					id, it.Name, source, pvpVendors[listed[found[0]]].Name, attSelects[id][0])
			} else {
				vendorUnnamed++
				warn("item %d %q: %s %s sells it, AllTheThings names no vendor; AllTheThings is not followed",
					id, it.Name, source, pvpVendors[listed[found[0]]].Name)
			}
			it.NPC = found[0]
			if it.Honor == 0 && len(it.Marks) == 0 {
				it.Gold = it.Buy
			}
		default:
			vendorOther++
			warn("item %d %q: %s %s sells it, AllTheThings says vendor %d; AllTheThings is not followed",
				id, it.Name, source, pvpVendors[listed[found[0]]].Name, it.NPC)
			it.NPC = found[0]
		}
		if where.Stocked[id] {
			vendorFromTables++
		} else {
			vendorByFaction++
		}
		if bg := pvpVendors[listed[it.NPC]].BG; bg != it.BG && it.Source == "rep" {
			warn("item %d %q: its vendor is of battleground %q, AllTheThings lists it under %q; the vendor's is used", id, it.Name, bg, it.BG)
			it.BG = bg
		}
	}
	// An item sold to both sides has a vendor on each side, and needs standing
	// with that side's faction of the battleground. The vendors come from the
	// client tables first, then from the places AllTheThings lists the item.
	bothSides, bothStocked, factionsByBG := 0, 0, 0
	for _, id := range sortedItems(items) {
		it := items[id]
		if it.Side != "" || it.NPC == 0 {
			continue
		}
		bySide := map[string]int{}
		for _, npc := range slices.Concat(where.Vendors[id], it.SeenNPCs) {
			if i, ok := listed[npc]; ok {
				if side := pvpVendors[i].Side; side != "" && bySide[side] == 0 {
					bySide[side] = npc
				}
			}
		}
		if bySide["H"] == 0 || bySide["A"] == 0 {
			warn("item %d %q is sold to both sides but only one side's vendor is known; that one is written for both", id, it.Name)
			continue
		}
		it.NPCs = bySide
		bothSides++
		if where.Stocked[id] && slices.Contains(where.Vendors[id], bySide["H"]) && slices.Contains(where.Vendors[id], bySide["A"]) {
			bothStocked++
		}
		if it.Standing == 0 {
			continue
		}
		factions := bgFactions[it.BG]
		if it.Faction == 0 && factions != nil {
			// The item's own row names no faction, only a standing: it is the
			// standing with the battleground's faction of the buyer's side.
			it.Factions = factions
			factionsByBG++
			continue
		}
		if factions == nil || (it.Faction != factions["H"] && it.Faction != factions["A"]) {
			warn("item %d %q is sold to both sides and needs standing with faction %d, which is not a faction of battleground %q; it is written for both sides", id, it.Name, it.Faction, it.BG)
			continue
		}
		it.Factions = factions
	}
	// What AllTheThings writes about the standing of a battleground item,
	// place by place, against what was settled above.
	repSame, repNone, repOther := 0, 0, 0
	for _, id := range sortedItems(items) {
		it := items[id]
		if it.Source != "rep" || it.Standing == 0 {
			continue
		}
		for _, seen := range it.Reps {
			faction := it.Faction
			if it.Factions != nil {
				faction = it.Factions[seen.Side]
			}
			switch {
			case seen.Faction == 0 && seen.Standing == 0:
				repNone++
			case seen.Standing == it.Standing && (seen.Faction == faction || seen.Faction == 0):
				repSame++
			default:
				repOther++
				warn("item %d %q: it needs standing %d with faction %d (%s), AllTheThings writes standing %d with faction %d there; AllTheThings is not followed",
					id, it.Name, it.Standing, faction, sideWord[seen.Side], seen.Standing, seen.Faction)
			}
		}
	}

	// AllTheThings' vendors against the reputation their stock needs.
	for _, v := range pvpVendors {
		for _, id := range sortedInts(stock[v.ID]) {
			it := items[id]
			if it == nil || v.Side == "" {
				continue
			}
			if side := factionSide[it.NeedFaction]; side != "" && side != v.Side {
				warn("vendor %d %q is a vendor of %s in AllTheThings but sells item %d, which needs standing with a faction of %s",
					v.ID, v.Name, sideWord[v.Side], id, sideWord[side])
			}
		}
	}

	// A side's tabards in the order of their price: the dearer one is the
	// "elite" tabard of the higher rank.
	tabardRank := map[int]int{}
	for _, side := range []string{"H", "A"} {
		var ids []int
		for _, id := range sortedItems(items) {
			if it := items[id]; it.Source == "honor" && it.Inv == 19 && it.Side == side {
				ids = append(ids, id)
			}
		}
		sort.SliceStable(ids, func(a, b int) bool { return items[ids[a]].Gold < items[ids[b]].Gold })
		for i, id := range ids {
			if i < len(ranks.Tabards) {
				tabardRank[id] = ranks.Tabards[i]
			}
		}
	}
	// clientRank returns the rank the client's table gives an honor vendor item.
	clientRank := func(it *item) int {
		b := base[it.ID]
		switch {
		case it.Kind == "mount":
			return ranks.Mount
		case strings.Contains(it.Name, "Battle Standard"):
			return ranks.Standard
		case it.Inv == 19:
			return tabardRank[it.ID]
		case b.num("ClassID") == 2 || it.Inv == 14 || it.Inv == 23:
			return ranks.Weapon
		}
		return ranks.Slot[it.Inv]
	}

	// rankOf settles an item's PvP rank: the one of the client's table. With
	// -check, Wowhead's tooltip is read too and a difference is reported.
	// Wowhead only checks these items: when it does not answer, the run goes
	// on, and the report says how many comparisons were not made.
	var silent []int
	var silentWhy error
	ranked, rankSame, rankOther, rankUnknown := 0, 0, 0, 0
	rankOf := func(it *item, rank int) (int, error) {
		ranked++
		if rank == 0 {
			warn("item %d %q: no rank reward of the client's table stands for it", it.ID, it.Name)
		}
		if !checkRanks {
			return rank, nil
		}
		found, err := web.item(it.ID)
		if err != nil {
			silent, silentWhy = append(silent, it.ID), err
			return rank, nil
		}
		switch {
		case !found.Found:
			rankUnknown++
			warn("item %d %q is not on Wowhead: its rank %d is not compared", it.ID, it.Name, rank)
		case found.Rank != rank:
			rankOther++
			warn("item %d %q: the client's table gives rank %d, Wowhead's tooltip says %d; the client's table is used", it.ID, it.Name, rank, found.Rank)
		default:
			rankSame++
		}
		return rank, nil
	}

	// Seals: the slot each one upgrades, and its rank.
	seals := map[int]*item{} // inventory type -> seal
	for _, id := range sortedItems(items) {
		it := items[id]
		if it.Source != "honor" || !strings.Contains(it.Name, "Seal") || it.Inv != 0 || it.NPC != 0 {
			continue
		}
		for _, w := range sealSlots {
			if strings.Contains(it.Name, w.Word) {
				rank, err := rankOf(it, ranks.Seal[w.Inv])
				if err != nil {
					return err
				}
				it.Source, it.Slot, it.Rank = "seal", w.Inv, rank
				it.Side = "" // listed once, under one side's header, but sold to both
				seals[w.Inv] = it
				break
			}
		}
		if it.Source != "seal" {
			warn("seal %d %q: slot not recognised", it.ID, it.Name)
		}
	}

	// Honor and mark prices: the ones AllTheThings records. It records them
	// for one side's items. The price of a piece follows its quality, item
	// level and slot, not its side or class, so an item AllTheThings records
	// no price for takes the price it records for the items of that quality,
	// item level and slot, when it records one and the same for all of them.
	// The client's tables are the check: its item table marks what is bought
	// for honor, and its cost table has every price as a row.
	priceKey := func(it *item) string { return fmt.Sprintf("%d/%d/%d", it.Quality, it.ItemLvl, it.Inv) }
	alike := map[string]*cost{}    // quality, item level and slot -> the price recorded for such items
	differing := map[string]bool{} // ... for which AllTheThings records more than one price
	priced := func(it *item) bool {
		if it.Source != "honor" && it.Source != "seal" {
			return false
		}
		s := groupOf[it.ID]
		return s == nil || s.Grade != "epic" // an epic piece costs its rare piece and a seal
	}
	for _, id := range sortedItems(items) {
		it := items[id]
		if !priced(it) || it.Source == "seal" || (it.Honor == 0 && len(it.Marks) == 0) {
			continue
		}
		c := &cost{Honor: it.Honor, Marks: it.Marks}
		if known := alike[priceKey(it)]; known != nil && known.key() != c.key() {
			differing[priceKey(it)] = true
		} else {
			alike[priceKey(it)] = c
		}
	}
	for _, key := range sortedKeys(differing) {
		warn("AllTheThings records more than one price for items of quality/item level/slot %s; none of them is given to an item it records no price for", key)
	}
	offRow := map[string][]int{} // prices that are no row of the client's cost table -> the items that have them
	priceRecorded, priceCopied := 0, 0
	for _, id := range sortedItems(items) {
		it := items[id]
		if !priced(it) {
			continue
		}
		recorded := &cost{Honor: it.Honor, Marks: it.Marks}
		_, known := sparse[id]["Flags_0"]
		forHonor := sparse[id].num("Flags_0")&honorSold != 0
		switch {
		case !recorded.empty():
			if known && !forHonor {
				warn("item %d %q: AllTheThings records the price %s, the client's item table does not mark it as bought for honor; AllTheThings' price is kept",
					id, it.Name, recorded.key())
			}
			priceRecorded++
		case known && !forHonor:
			continue // bought for gold alone
		default:
			like := alike[priceKey(it)]
			if like == nil || differing[priceKey(it)] {
				if known {
					skip(id, "it is bought for honor by the client's item table, and AllTheThings records no price for it, nor one price for the items of its quality (%d), item level (%d) and slot (%d)",
						it.Quality, it.ItemLvl, it.Inv)
				}
				continue
			}
			it.Honor, it.Marks, it.Mirrored = like.Honor, like.Marks, true
			priceCopied++
		}
		c := &cost{Honor: it.Honor, Marks: it.Marks}
		if !clientCosts[c.key()] {
			offRow[c.key()] = append(offRow[c.key()], id)
		}
		if known && it.Source == "honor" && sparse[id].num("Flags_1")&honorDirect == 0 {
			warn("item %d %q has an honor price in AllTheThings, but the client's item table does not flag it like the other items bought for honor", id, it.Name)
		}
	}
	// A price that is no row of the client's cost table is not a price of
	// the game: AllTheThings is wrong, or the price changed.
	for _, key := range sortedKeys(offRow) {
		for _, id := range offRow[key] {
			skip(id, "the price %s that AllTheThings records is no row of the client's cost table (%d items have it)", key, len(offRow[key]))
		}
	}

	// Epic Premier armor: the rare piece of the same set and slot, plus the
	// slot's seal. The rank is the seal's.
	rareOf := map[string]int{}
	for _, id := range sortedInts(groupOf) {
		if s := groupOf[id]; s.Grade == "rare" {
			key := s.Group + "/" + strconv.Itoa(items[id].Inv)
			if other := rareOf[key]; other != 0 {
				warn("rare pieces %d %q and %d %q are of the same set and slot; the first is the one its epic piece upgrades", other, items[other].Name, id, items[id].Name)
				continue
			}
			rareOf[key] = id
		}
	}
	for _, id := range sortedItems(items) {
		s := groupOf[id]
		if s == nil || s.Grade != "epic" {
			continue
		}
		it := items[id]
		it.Source = "upgrade"
		it.From = rareOf[s.Group+"/"+strconv.Itoa(it.Inv)]
		if it.From == 0 {
			skip(id, "it is an epic piece with no rare piece in its set")
		}
		if seal := seals[it.Inv]; seal != nil {
			it.Seal, it.Rank = seal.ID, seal.Rank
			it.Honor, it.Marks, it.Mirrored = 0, nil, false
		} else {
			skip(id, "it is an epic piece, and there is no seal for its slot")
		}
	}
	// AllTheThings' own grouping of the Premier armor, as a check.
	attRare := map[string]int{}
	for id, s := range attGroup {
		if s.Grade == "rare" && items[id] != nil {
			attRare[s.Group+"/"+strconv.Itoa(items[id].Inv)] = id
		}
	}
	paired, completed := 0, 0
	for _, id := range sortedInts(attGroup) {
		s, it := attGroup[id], items[id]
		switch {
		case it == nil:
		case groupOf[id] == nil:
			warn("item %d %q: AllTheThings lists it in a Premier set, the client tables put it in none; it is not treated as a set piece", id, it.Name)
		case s.Grade == "epic":
			from := attRare[s.Group+"/"+strconv.Itoa(it.Inv)]
			switch {
			case from == it.From:
			case from == 0:
				warn("epic %d %q: by the client's sets it is the upgrade of item %d, AllTheThings lists no rare piece for it; the client's sets are used", id, it.Name, it.From)
			default:
				warn("epic %d %q: by the client's sets it is the upgrade of item %d, by AllTheThings of item %d; the client's sets are used", id, it.Name, it.From, from)
			}
		}
	}
	for id, s := range groupOf {
		if s.Grade == "epic" {
			paired++
		}
		if !attSeen[id] {
			completed++
		}
	}
	// The open Darkspear Islands items (rules.go): a row or a source for any
	// of the ten is news.
	sourced, err := clientSourced(build)
	if err != nil {
		return err
	}
	for _, open := range openItems {
		for _, id := range []int{open.Horde, open.Alliance} {
			_, row := sparse[id]
			if row || sourced[id] {
				warn("item %d of the open items of rules.go now has a row in the client's item table (%v) or a source in the appearance collection (%v); look at the pair %d and %d again",
					id, row, sourced[id], open.Horde, open.Alliance)
			}
		}
		if items[open.Horde] == nil || items[open.Alliance] != nil {
			warn("the open items %d and %d of rules.go: the Horde's is expected in the data and the Alliance's is not; this has changed", open.Horde, open.Alliance)
		}
	}
	for _, id := range hotfixLeft.Removed {
		if it := items[id]; it != nil {
			warn("item %d %q has a hotfix record of the status that stands for a removed row; it is still in the data", id, it.Name)
		}
	}
	// What the client tables list and AllTheThings does not, and what a
	// hotfix changes in an item of the data.
	for _, id := range sortedItems(items) {
		it := items[id]
		if by := listedBy[id]; by != "" && !attSeen[id] {
			warn("item %d %q is listed by the client's %s; AllTheThings does not list it", id, it.Name, by)
		}
		for _, change := range changed[id] {
			warn("item %d %q: a hotfix changes %s; the hotfix is used", id, it.Name, change)
		}
	}

	// Ranks of the remaining honor vendor items, and the cost check. The rare
	// Premier armor needs no rank and is not looked up.
	for _, id := range sortedItems(items) {
		it := items[id]
		if it.Source == "honor" && it.Rank == 0 && groupOf[id] == nil {
			rank, err := rankOf(it, clientRank(it))
			if err != nil {
				return err
			}
			it.Rank = rank
		}
		if it.Honor != 0 || len(it.Marks) != 0 {
			c := &cost{Honor: it.Honor, Marks: it.Marks}
			it.Checked = clientCosts[c.key()] // an item with a price that is not a row is skipped above
		} else if (it.Source == "honor" || it.Source == "seal") && it.Gold == 0 {
			skip(it.ID, "it is sold by an honor vendor and has no price: no honor, no marks, no gold")
		}
	}

	// With -check, Wowhead is the second opinion on an item's facts too: for
	// every item it was asked about for a rank, and every item whose facts
	// come from a hotfix row. The slot is counted apart: Wowhead numbers a few
	// slots otherwise than the client.
	factsAsked, factsSame, factsUnknown, factsSilent := 0, 0, 0, 0
	var slotOther []int
	whPlaceSame, whPlaceOther := 0, 0
	if checkRanks {
		for _, id := range sortedItems(items) {
			it := items[id]
			facts, ok := sparse[id]
			if !ok || (it.Rank == 0 && !hotfixed[id]) || it.Source == "upgrade" {
				continue // an upgrade's rank is its seal's: it was not asked about
			}
			factsAsked++
			found, err := web.item(id)
			if err != nil {
				factsSilent++
				if !slices.Contains(silent, id) {
					silent, silentWhy = append(silent, id), err
				}
				continue
			}
			if !found.Found {
				factsUnknown++
				continue
			}
			theirs, same := found.row(), true
			for _, column := range []string{"Display_lang", "OverallQualityID", "ItemLevel", "RequiredLevel", "BuyPrice", "MinFactionID", "MinReputation"} {
				if column == "BuyPrice" && it.Gold == 0 {
					continue // not sold for gold: the data writes no gold price
				}
				ours := facts[column]
				if column != "Display_lang" {
					ours = strconv.Itoa(facts.num(column))
				}
				if ours != theirs[column] {
					same = false
					warn("item %d %q: %s is %q in the client's tables and %q on Wowhead; the client's tables are used", id, it.Name, column, ours, theirs[column])
				}
			}
			if same {
				factsSame++
			}
			if facts.num("InventoryType") != found.Inv {
				slotOther = append(slotOther, id)
			}
			// Where it comes from, when Wowhead names one place and the data another.
			switch {
			case found.Vendor != 0 && (it.NPC != 0 || it.NPCs != nil):
				if it.NPC == found.Vendor || it.NPCs["H"] == found.Vendor || it.NPCs["A"] == found.Vendor {
					whPlaceSame++
				} else {
					whPlaceOther++
					warn("item %d %q: the data names vendor %d, Wowhead vendor %d; Wowhead is not followed", id, it.Name, it.NPC, found.Vendor)
				}
			case found.Chest != 0 && it.Source == "chest":
				if it.Chest == found.Chest {
					whPlaceSame++
				} else {
					whPlaceOther++
					warn("item %d %q: by AllTheThings it is found in item %d, by Wowhead in item %d; AllTheThings is used", id, it.Name, it.Chest, found.Chest)
				}
			case found.Quest != 0 && it.Source == "quest":
				if slices.Contains(it.Quests, found.Quest) {
					whPlaceSame++
				} else {
					whPlaceOther++
					warn("item %d %q: the data names quest %d, Wowhead quest %d; Wowhead is not followed", id, it.Name, it.Quest, found.Quest)
				}
			}
		}
		if len(silent) > 0 {
			warn("Wowhead did not answer for %d items, so their ranks and facts are not compared with it (%v)", len(silent), silentWhy)
		}
	}

	// Only vendors and quests that items point at are written.
	usedVendors, usedQuests := map[int]bool{}, map[int]bool{}
	for _, it := range items {
		usedVendors[it.NPC] = true
		for _, npc := range it.NPCs {
			usedVendors[npc] = true
		}
		usedQuests[it.Quest] = true
		for _, q := range it.Quests {
			usedQuests[q] = true
		}
	}

	// Who the vendors are: rules.go says it, since the client has no row for
	// them. Where they stand comes from the client's vendor tables;
	// AllTheThings is compared, and used for a vendor the tables do not place.
	spots, err := clientSpots(build)
	if err != nil {
		return err
	}
	placed, placedByATT := 0, 0
	for _, v := range pvpVendors {
		known := vendors[v.ID]
		at, ok := spots[v.ID]
		switch {
		case !ok:
			if known.Map != "" && usedVendors[v.ID] {
				placedByATT++
			}
			continue
		case known.Map != "" && usedVendors[v.ID] && (known.Map != at.Map || math.Abs(known.X-at.X) > 1 || math.Abs(known.Y-at.Y) > 1):
			warn("vendor %d %q: the client tables place it in %s at %g, %g, AllTheThings in %s at %g, %g; the client tables are used",
				v.ID, v.Name, at.Map, at.X, at.Y, known.Map, known.X, known.Y)
		}
		known.Map, known.X, known.Y = at.Map, at.X, at.Y
		if usedVendors[v.ID] {
			placed++
		}
	}

	// The client's own vendor lists: everything it says a PvP vendor sells
	// must be in the data. The lists hold only items with an appearance, so
	// they cannot show that an item is not sold.
	checkVendors := map[int]bool{}
	for _, v := range pvpVendors {
		checkVendors[v.ID] = true
	}
	for npc := range usedVendors {
		if npc != 0 {
			checkVendors[npc] = true
		}
	}
	confirmed := map[int]bool{}
	for _, npc := range sortedInts(checkVendors) {
		for _, id := range sortedInts(stock[npc]) {
			switch {
			case items[id] != nil:
				confirmed[id] = true
			case skipItems[id] == "" && !dropped[id]:
				warn("the client's vendor table lists item %d at vendor %d; it is not in the data", id, npc)
			}
		}
	}

	// What the window relies on, checked on the items as they will be written.
	for _, id := range sortedItems(items) {
		it := items[id]
		if it.Source == "rep" && it.Standing != 0 && it.Faction == 0 && (it.Factions["H"] == 0 || it.Factions["A"] == 0) {
			skip(id, "it needs standing %d but names no faction, or not one for each side: the window would not ask for the standing", it.Standing)
		}
		if factions := bgFactions[it.BG]; it.Source == "rep" && it.Standing != 0 && factions != nil {
			for _, side := range []string{"H", "A"} {
				faction := it.Faction
				if it.Factions != nil {
					faction = it.Factions[side]
				} else if it.Side != side {
					continue
				}
				if faction != factions[side] {
					skip(id, "it is of battleground %q and needs standing with faction %d for %s, which is not that side's faction there", it.BG, faction, sideWord[side])
				}
			}
		}
		for _, npc := range append([]int{it.NPC}, it.NPCs["H"], it.NPCs["A"]) {
			if npc != 0 && (vendors[npc] == nil || vendors[npc].Name == "") {
				skip(id, "it names vendor %d, who has no name in the data", npc)
			}
		}
		for _, q := range append([]int{it.Quest}, it.Quests...) {
			if q != 0 && quests[q] == nil {
				skip(id, "it names quest %d, which is not in the data", q)
			}
		}
		if it.Source == "upgrade" && (items[it.From] == nil || items[it.Seal] == nil) {
			skip(id, "it names a rare piece (%d) or a seal (%d) that is not in the data", it.From, it.Seal)
		}
	}

	// The file about to be replaced is read to report what changes: an item
	// that goes, loses a part of the price it has there, or has another price.
	lost, gone, repriced := 0, 0, 0
	oldRead, oldPriced, oldUpgrades := 0, 0, 0
	before := map[int]*oldItem{}
	old, err := os.ReadFile(out)
	switch {
	case errors.Is(err, os.ErrNotExist):
		warn("there is no data file at %s to replace, so no price is compared with an old one", out)
	case err != nil:
		warn("the data file being replaced cannot be read, so no price is compared with the old one: %v", err)
	default:
		var unread []string
		var whole bool
		before, unread, whole = oldItems(string(old))
		switch {
		case !whole:
			warn("the data file being replaced ends, or starts another table, before its items table is closed, after %d items: it may be cut off, and only those items are compared", len(before))
		case len(unread) > 0:
			warn("the data file being replaced has %d lines in its items table that this program cannot read, the first being %q: those are not compared", len(unread), unread[0])
		case len(before) == 0:
			warn("the data file being replaced has no items table this program can read: nothing is compared with it")
		}
	}

	// The skipped items are left out, and with them an upgrade made from a
	// piece or a seal that is left out.
	leftOut := 0
	settled := map[int]bool{}
	for more := true; more; {
		more = false
		for _, id := range sortedInts(skipped) {
			if settled[id] {
				continue
			}
			settled[id] = true
			name := skipNames[id]
			if it := items[id]; it != nil {
				name = it.Name
			}
			delete(items, id)
			leftOut++
			warn("item %d %q is left out: %s", id, name, strings.Join(skipped[id], "; "))
		}
		for _, id := range sortedItems(items) {
			if it := items[id]; it.Source == "upgrade" && (items[it.From] == nil || items[it.Seal] == nil) {
				skip(id, "its rare piece (%d) or its seal (%d) is left out", it.From, it.Seal)
				more = true
			}
		}
	}
	oldRead = len(before)
	for _, id := range sortedInts(before) {
		was := before[id]
		if !was.cost().empty() || was.Gold != 0 {
			oldPriced++
		}
		if was.Source == "upgrade" {
			oldUpgrades++
		}
		it := items[id]
		if it == nil {
			gone++
			if !settled[id] {
				warn("item %d %q is in the data file being replaced and not in the new one", id, was.Name)
			}
			continue
		}
		now := &oldItem{Source: it.Source, Honor: it.Honor, Marks: it.Marks, Gold: it.Gold, From: it.From, Seal: it.Seal}
		if was.payment() == now.payment() {
			continue
		}
		parts := was.lostTo(now)
		if len(parts) == 0 {
			repriced++
			warn("item %d %q: its price was %s and is now %s", id, it.Name, was.payment(), now.payment())
			continue
		}
		lost++
		warn("item %d %q loses %s: it was %s and is now %s", id, it.Name, strings.Join(parts, ", "), was.payment(), now.payment())
	}
	// Only vendors and quests that the written items point at are written.
	writeVendors, writeQuests := map[int]bool{}, map[int]bool{}
	for _, it := range items {
		writeVendors[it.NPC] = true
		for _, npc := range it.NPCs {
			writeVendors[npc] = true
		}
		writeQuests[it.Quest] = true
		for _, q := range it.Quests {
			writeQuests[q] = true
		}
	}

	text := render(build, items, vendors, quests, writeVendors, writeQuests)
	if err := os.MkdirAll(filepath.Dir(out), 0o755); err != nil {
		return err
	}
	if err := os.WriteFile(out, []byte(text), 0o644); err != nil {
		return err
	}

	if report {
		counts := map[string]int{}
		priced := map[string]int{}
		for _, it := range items {
			counts[it.Source]++
			if it.Honor != 0 || len(it.Marks) != 0 || it.Gold != 0 || it.Source == "upgrade" || it.Source == "quest" || it.Source == "chest" {
				priced[it.Source]++
			}
		}
		fmt.Printf("build %s, %d items written to %s\n", build, len(items), out)
		fmt.Printf("%d items are left out: this run could not vouch for them\n", leftOut)
		for _, source := range sortedKeys(counts) {
			fmt.Printf("  %-8s %4d items, %4d with a price or source\n", source, counts[source], priced[source])
		}
		sort.Strings(warnings)
		fromHotfix := 0
		for id := range items {
			if hotfixed[id] {
				fromHotfix++
			}
		}
		fmt.Printf("%d hotfix rows of the item table read; %d items of the data have their facts from one\n", hotfixRead, fromHotfix)
		fmt.Printf("%d items of the hotfix file left out: %d with no valid record, %d with a valid row beside a record that is not valid, %d with different valid rows\n",
			hotfixLeft.total(), hotfixLeft.NoRow, hotfixLeft.Mixed, hotfixLeft.Conflict)
		fmt.Printf("%d items are in neither (facts from Wowhead): %v\n", len(missing), sortedInts(missing))
		fmt.Printf("%d honor prices are the ones AllTheThings records for the item; %d are the price it records for the items of that quality, item level and slot\n", priceRecorded, priceCopied)
		fromTables, fromATT := 0, 0
		for id, it := range items {
			switch it.Source {
			case "honor", "upgrade", "seal", "rep":
				if listedBy[id] != "" {
					fromTables++
				} else {
					fromATT++
				}
			}
		}
		fmt.Printf("%d vendor items are listed by the client tables (ItemSet, the vendor tables, the item table); %d by AllTheThings alone\n", fromTables, fromATT)
		fmt.Printf("%d epic pieces are paired with their rare piece by the client's sets; %d set pieces are not in AllTheThings\n", paired, completed)
		fmt.Printf("%d battleground vendor items have their battleground from the client tables (%d of them from the area of their spell); %d from AllTheThings alone\n", bgFromTables, bgFromSpells, bgFromATT)
		fmt.Printf("%d items are twins of the other side's form; the factions' names decide %d of them\n", len(twins), len(twins)-len(twinsByWords))
		fmt.Printf("%d items are confirmed at their vendor by the client's vendor tables\n", len(confirmed))
		fmt.Printf("%d items have their PvP rank from the client's RenownRewards table\n", ranked)
		total := 0
		var rules []string
		for _, how := range sortedKeys(sideBy) {
			total += sideBy[how]
			rules = append(rules, fmt.Sprintf("%d by %s", sideBy[how], how))
		}
		alone := 0
		var kinds []string
		for _, kind := range sortedKeys(sideFromATT) {
			alone += sideFromATT[kind]
			kinds = append(kinds, fmt.Sprintf("%d %s", sideFromATT[kind], kind))
		}
		fmt.Printf("%d vendor items have their side from the client tables (%s)\n", total, strings.Join(rules, ", "))
		fmt.Printf("%d vendor items have their side from AllTheThings alone (%s)\n", alone, strings.Join(kinds, ", "))
		fmt.Printf("%d items have their vendor from the client's vendor tables, %d by the faction they need; %d from AllTheThings alone, %d from Wowhead alone\n", vendorFromTables, vendorByFaction, vendorFromATT, vendorFromWowhead)
		fmt.Printf("%d vendors are placed by the client tables; %d by AllTheThings alone\n", placed, placedByATT)
		fmt.Printf("%d quest rewards that neither a client table nor AllTheThings lists have their quest from Wowhead\n", fromWowheadQuest)
		fmt.Printf("%d items sold to both sides have a vendor for each side: %d by the client's vendor tables, %d by the places AllTheThings lists them\n", bothSides, bothStocked, bothSides-bothStocked)
		fmt.Printf("%d of them need a standing, with their battleground's faction of the buyer's side: their own row names no faction\n", factionsByBG)
		// What a second source confirms. "Decided by" is in the lines above.
		confirmed, unrecorded := 0, 0
		for _, it := range items {
			if (it.Source == "honor" || it.Source == "seal") && it.Honor != 0 {
				if it.Mirrored {
					unrecorded++
				} else {
					confirmed++
				}
			}
		}
		fmt.Println("checked against AllTheThings:")
		fmt.Printf("  honor prices: they are AllTheThings' own (%d recorded for the item, %d for the items like it); each is a row of the client's cost table, or the item is left out\n", confirmed, unrecorded)
		fmt.Printf("  vendors: %d of %d are the vendor AllTheThings names too; it names none for %d, another for %d\n", vendorSame, vendorSame+vendorUnnamed+vendorOther, vendorUnnamed, vendorOther)
		fmt.Printf("  standings: %d from the item's own row, %d taken from AllTheThings where the row asks for none\n", standingOwn, standingATT)
		fmt.Printf("  standings: of the places AllTheThings lists these items, %d write the same standing and faction, %d write none, %d another\n", repSame, repNone, repOther)
		if checkRanks {
			fmt.Println("checked against Wowhead:")
			fmt.Printf("  ranks: of %d, %d are the rank of Wowhead's tooltip, %d differ, %d are not on Wowhead, %d got no answer\n",
				ranked, rankSame, rankOther, rankUnknown, ranked-rankSame-rankOther-rankUnknown)
			fmt.Printf("  facts (name, quality, levels, gold price, faction, standing): %d items asked, %d agree in all, %d differ, %d are not on Wowhead, %d got no answer\n",
				factsAsked, factsSame, factsAsked-factsSame-factsUnknown-factsSilent, factsUnknown, factsSilent)
			fmt.Printf("  slot: %d of them are numbered otherwise on Wowhead: %v\n", len(slotOther), slotOther)
			fmt.Printf("  vendor, chest or quest: for %d of them Wowhead names the one the data has, for %d another\n", whPlaceSame, whPlaceOther)
		} else {
			fmt.Println("not checked against Wowhead: run with -check")
		}
		fmt.Printf("the data file being replaced: %d items read, %d with a price and %d upgrades; %d lose a part of what they are got for, %d have another price, %d are gone\n",
			oldRead, oldPriced, oldUpgrades, lost, repriced, gone)
		fmt.Printf("%d warnings\n", len(warnings))
		for _, w := range warnings {
			fmt.Println("  " + w)
		}
	}
	return nil
}

func render(build string, items map[int]*item, vendors map[int]*vendor, quests map[int]*quest,
	usedVendors, usedQuests map[int]bool) string {
	var b strings.Builder
	b.WriteString("-- GENERATED by tools/builddata. Do not edit by hand: run the generator instead.\n")
	b.WriteString("-- Battleground quests, the items no client table lists, and the check of the rest:\n")
	b.WriteString("--   AllTheThings (https://github.com/ATTWoWAddon/AllTheThings), MIT License,\n")
	b.WriteString("--   Copyright (c) AllTheThings WoW Addon.\n")
	b.WriteString("-- Item facts, gold prices, required standings, PvP ranks, the Premier sets and which\n")
	b.WriteString("--   rare piece an epic one upgrades:\n")
	b.WriteString("--   the WoW Forever client tables, build " + build + ", read through wago.tools.\n")
	b.WriteString("-- Which items a vendor sells, to which side and for which battleground: the client\n")
	b.WriteString("--   tables where they say it, AllTheThings where they do not.\n")
	b.WriteString("-- The facts of items the client's item table has no row for: the client's hotfix\n")
	b.WriteString("--   rows, from the DBCache file Raidbots collects (https://www.raidbots.com/developers),\n")
	b.WriteString("--   and Wowhead's WoW Forever database (https://www.wowhead.com/forever) for the rest.\n")
	b.WriteString("-- Honor and mark costs, the PvP vendors and the Gurubashi Arena's rewards: AllTheThings.\n")
	b.WriteString("-- The quest of a battle tabard AllTheThings does not list: Wowhead.\n")
	b.WriteString("--\n")
	b.WriteString("-- items[id]: name, q quality, ilvl, lvl required level, inv inventory type\n")
	b.WriteString("--   (0: not worn, such as a mount or a battle standard),\n")
	b.WriteString("--   classes (absent: any class), armor, kind (\"mount\"), side \"H\"/\"A\" (absent: both),\n")
	b.WriteString("--   src: honor (honor hall vendor; `npc` when it is one that sells for gold),\n")
	b.WriteString("--   upgrade (rare piece `from` + `seal`), seal (upgrades inventory type `slot`),\n")
	b.WriteString("--   rep (battleground vendor `npc`), quest (reward of `quest`; `quests` when each side has its own),\n")
	b.WriteString("--   npcs and factions { H = , A = }: sold to both sides, the vendor and the faction of each\n")
	b.WriteString("--   (in place of npc and faction),\n")
	b.WriteString("--   chest (found in the item `chest`, the bag of the Gurubashi Arena's treasure chest),\n")
	b.WriteString("--   arena: a reward of the Gurubashi Arena, from its chest or from its quest,\n")
	b.WriteString("--   bg battleground, honor, marks, gold (copper), rank PvP rank needed,\n")
	b.WriteString("--   faction + standing (5 Friendly, 6 Honored, 7 Revered, 8 Exalted),\n")
	b.WriteString("--   mirrored: AllTheThings records the price for the other side's counterpart only,\n")
	b.WriteString("--   unchecked: price not found in the client's cost table.\n")
	b.WriteString("WarkitData = {\n")
	b.WriteString("  build = " + quote(build) + ",\n")
	b.WriteString("  marks = { WSG = 20558, AB = 20559, AV = 20560, DI = 274895 },\n")
	b.WriteString("  items = {\n")
	for _, id := range sortedItems(items) {
		it := items[id]
		fields := []string{"name = " + quote(it.Name)}
		add := func(format string, args ...any) { fields = append(fields, fmt.Sprintf(format, args...)) }
		if it.ItemLvl != 0 {
			add("q = %d, ilvl = %d, lvl = %d, inv = %d", it.Quality, it.ItemLvl, it.ReqLvl, it.Inv)
		}
		if len(it.Classes) > 0 {
			quoted := make([]string, len(it.Classes))
			for i, c := range it.Classes {
				quoted[i] = quote(c)
			}
			add("classes = { %s }", strings.Join(quoted, ", "))
		}
		if it.Armor != "" {
			add("armor = %s", quote(it.Armor))
		}
		if it.Kind != "" {
			add("kind = %s", quote(it.Kind))
		}
		if it.Side != "" {
			add("side = %s", quote(it.Side))
		}
		add("src = %s", quote(it.Source))
		if it.BG != "" {
			add("bg = %s", quote(it.BG))
		}
		if it.Chest != 0 {
			add("chest = %d", it.Chest)
		}
		if it.Arena {
			add("arena = true")
		}
		if it.From != 0 {
			add("from = %d", it.From)
		}
		if it.Seal != 0 {
			add("seal = %d", it.Seal)
		}
		if it.Slot != 0 {
			add("slot = %d", it.Slot)
		}
		if it.Honor != 0 {
			add("honor = %d", it.Honor)
		}
		if len(it.Marks) > 0 {
			var marks []string
			for _, key := range sortedKeys(it.Marks) {
				marks = append(marks, fmt.Sprintf("%s = %d", key, it.Marks[key]))
			}
			add("marks = { %s }", strings.Join(marks, ", "))
		}
		if it.Gold != 0 {
			add("gold = %d", it.Gold)
		}
		if it.Rank != 0 {
			add("rank = %d", it.Rank)
		}
		if it.Factions != nil {
			add("factions = { H = %d, A = %d }", it.Factions["H"], it.Factions["A"])
		} else if it.Faction != 0 {
			add("faction = %d", it.Faction)
		}
		if it.Standing != 0 {
			add("standing = %d", it.Standing)
		}
		if it.NPCs != nil {
			add("npcs = { H = %d, A = %d }", it.NPCs["H"], it.NPCs["A"])
		} else if it.NPC != 0 {
			add("npc = %d", it.NPC)
		}
		if it.Quest != 0 {
			add("quest = %d", it.Quest)
			if len(it.Quests) > 1 {
				sort.Ints(it.Quests)
				list := make([]string, len(it.Quests))
				for i, q := range it.Quests {
					list[i] = strconv.Itoa(q)
				}
				add("quests = { %s }", strings.Join(list, ", "))
			}
		}
		if it.Mirrored {
			add("mirrored = true")
		}
		if (it.Honor != 0 || len(it.Marks) > 0) && !it.Checked {
			add("unchecked = true")
		}
		fmt.Fprintf(&b, "    [%d] = { %s },\n", id, strings.Join(fields, ", "))
	}
	b.WriteString("  },\n  vendors = {\n")
	for _, id := range sortedInts(vendors) {
		if !usedVendors[id] {
			continue
		}
		v := vendors[id]
		fields := []string{"name = " + quote(v.Name)}
		if v.Side != "" {
			fields = append(fields, "side = "+quote(v.Side))
		}
		if v.BG != "" {
			fields = append(fields, "bg = "+quote(v.BG))
		}
		if v.Map != "" {
			fields = append(fields, "map = "+quote(v.Map), fmt.Sprintf("x = %g, y = %g", v.X, v.Y))
		}
		fmt.Fprintf(&b, "    [%d] = { %s },\n", id, strings.Join(fields, ", "))
	}
	b.WriteString("  },\n  quests = {\n")
	for _, id := range sortedInts(quests) {
		if !usedQuests[id] {
			continue
		}
		q := quests[id]
		fields := []string{"name = " + quote(q.Name)}
		if q.Side != "" {
			fields = append(fields, "side = "+quote(q.Side))
		}
		if q.BG != "" {
			fields = append(fields, "bg = "+quote(q.BG))
		}
		if q.Faction != 0 {
			fields = append(fields, fmt.Sprintf("faction = %d, standing = %d", q.Faction, q.Standing))
		}
		fmt.Fprintf(&b, "    [%d] = { %s },\n", id, strings.Join(fields, ", "))
	}
	b.WriteString("  },\n}\n")
	return b.String()
}

func quote(s string) string {
	s = strings.ReplaceAll(s, `\`, `\\`)
	s = strings.ReplaceAll(s, `"`, `\"`)
	s = strings.ReplaceAll(s, "\n", " ")
	return `"` + s + `"`
}

func sortedKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	return keys
}

// honorRow reads one row of the client's cost table. honor is false for a
// row that asks for no honor. An honor price is one amount of honor, marks,
// and nothing else: for a row that names honor or a mark twice, or also asks
// for gold, another item or currency, a rating, a standing or an achievement,
// price is "", since this program cannot write it down.
func honorRow(r row) (price string, honor bool) {
	c := &cost{Marks: map[string]int{}}
	honors, other := 0, false
	for i := 0; i < 5; i++ {
		n := strconv.Itoa(i)
		switch currency, count := r.num("CurrencyID_"+n), r.num("CurrencyCount_"+n); {
		case currency == honorCurrency:
			c.Honor += count
			honors++
		case currency != 0 && count != 0:
			other = true
		}
		switch part, count := r.num("ItemID_"+n), r.num("ItemCount_"+n); {
		case markKeys[part] != "":
			if _, twice := c.Marks[markKeys[part]]; twice {
				other = true
			}
			c.Marks[markKeys[part]] += count
		case part != 0 && count != 0:
			other = true
		}
	}
	if honors == 0 {
		return "", false
	}
	if honors > 1 {
		other = true
	}
	for _, column := range []string{"Money", "RequiredArenaRating", "ArenaBracket", "Flags", "MinFactionID", "MinReputation", "RequiredAchievement"} {
		if r.num(column) != 0 {
			other = true
		}
	}
	if other {
		return "", true
	}
	return c.key(), true
}

// oldItem is what a data file says about how one item is got.
type oldItem struct {
	Name, Source string
	Honor, Gold  int
	Marks        map[string]int
	From, Seal   int // an upgrade: the piece it is made from, and its seal
}

var (
	oldSectionRe = regexp.MustCompile(`^(\w+)\s*=\s*\{$`)
	// One entry of a data file: its id and what stands between its braces.
	oldEntryRe = regexp.MustCompile(`^\[\s*(\d+)\s*\]\s*=\s*\{(.*)\}\s*,?\s*(?:--.*)?$`)
)

// oldItems reads the items of a data file: every line of its items table.
// unread holds the lines of that table that are no item this program can
// read whole, cut short: a file in another layout, or with a price written
// in a way this program does not know, must not pass for a file whose items
// all kept their prices. whole is false when the file ends, or another table
// starts, before the items table is closed: a file cut off in the middle
// would otherwise pass with the items it still has.
func oldItems(text string) (items map[int]*oldItem, unread []string, whole bool) {
	items = map[int]*oldItem{}
	section := ""
	whole = true
	for _, raw := range strings.Split(strings.ReplaceAll(text, "\r", ""), "\n") {
		line := strings.TrimSpace(raw)
		if m := oldSectionRe.FindStringSubmatch(line); m != nil {
			if section == "items" {
				whole = false
			}
			section = m[1]
			continue
		}
		if section != "items" || line == "" || strings.HasPrefix(line, "--") {
			continue
		}
		if line == "}" || line == "}," {
			section = ""
			continue
		}
		it, id := oldEntry(line)
		if _, twice := items[id]; it == nil || twice {
			if len(line) > 60 {
				line = line[:60] + "..."
			}
			unread = append(unread, line)
			continue
		}
		items[id] = it
	}
	if section == "items" {
		whole = false
	}
	return items, unread, whole
}

// oldEntry reads one line of the items table, or returns nil.
func oldEntry(line string) (*oldItem, int) {
	m := oldEntryRe.FindStringSubmatch(line)
	if m == nil {
		return nil, 0
	}
	id, _ := strconv.Atoi(m[1])
	fields, ok := luaFields(m[2])
	if !ok {
		return nil, id
	}
	text := func(key string) (string, bool) {
		v := fields[key]
		if len(v) < 2 || v[0] != '"' || v[len(v)-1] != '"' {
			return "", false
		}
		return v[1 : len(v)-1], true
	}
	it := &oldItem{}
	if it.Name, ok = text("name"); !ok {
		return nil, id
	}
	if it.Source, ok = text("src"); !ok || it.Source == "" {
		return nil, id
	}
	for key, into := range map[string]*int{"honor": &it.Honor, "gold": &it.Gold, "from": &it.From, "seal": &it.Seal} {
		v, has := fields[key]
		if !has {
			continue
		}
		n, err := strconv.Atoi(v)
		if err != nil {
			return nil, id
		}
		*into = n
	}
	if v, has := fields["marks"]; has {
		if len(v) < 2 || v[0] != '{' || v[len(v)-1] != '}' {
			return nil, id
		}
		marks, ok := luaFields(v[1 : len(v)-1])
		if !ok {
			return nil, id
		}
		it.Marks = map[string]int{}
		for bg, count := range marks {
			n, err := strconv.Atoi(count)
			if err != nil {
				return nil, id
			}
			it.Marks[bg] = n
		}
	}
	return it, id
}

// luaFields reads the "key = value" pairs between the braces of a Lua table
// written on one line. A value is a number or a word, a string, or a table,
// which is returned as it is written. ok is false for anything else.
func luaFields(body string) (fields map[string]string, ok bool) {
	fields = map[string]string{}
	i := 0
	blank := func(c byte) bool { return c == ' ' || c == '\t' }
	word := func(c byte) bool {
		return c == '_' || (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
	}
	// text steps over the string that starts at i.
	text := func() bool {
		for i++; i < len(body) && body[i] != '"'; i++ {
			if body[i] == '\\' {
				i++
			}
		}
		if i >= len(body) {
			return false
		}
		i++
		return true
	}
	for {
		for i < len(body) && (blank(body[i]) || body[i] == ',') {
			i++
		}
		if i >= len(body) {
			return fields, true
		}
		start := i
		for i < len(body) && word(body[i]) {
			i++
		}
		key := body[start:i]
		for i < len(body) && blank(body[i]) {
			i++
		}
		if key == "" || i >= len(body) || body[i] != '=' {
			return nil, false
		}
		for i++; i < len(body) && blank(body[i]); i++ {
		}
		if i >= len(body) {
			return nil, false
		}
		start = i
		switch body[i] {
		case '"':
			if !text() {
				return nil, false
			}
		case '{':
			depth := 0
			for i < len(body) {
				switch body[i] {
				case '"':
					if !text() {
						return nil, false
					}
					continue
				case '{':
					depth++
				case '}':
					depth--
				}
				i++
				if depth == 0 {
					break
				}
			}
			if depth != 0 {
				return nil, false
			}
		default:
			for i < len(body) && body[i] != ',' {
				i++
			}
		}
		value := strings.TrimSpace(body[start:i])
		if _, twice := fields[key]; twice || value == "" {
			return nil, false
		}
		fields[key] = value
	}
}

func (o *oldItem) cost() *cost { return &cost{Honor: o.Honor, Marks: o.Marks} }

// parts names what the item is got for, one part each.
func (o *oldItem) parts() map[string]string {
	out := map[string]string{}
	if o.Honor != 0 {
		out["honor"] = fmt.Sprintf("%d honor", o.Honor)
	}
	for bg, count := range o.Marks {
		if count != 0 {
			out["mark "+bg] = fmt.Sprintf("%d %s marks", count, bg)
		}
	}
	if o.Gold != 0 {
		out["gold"] = fmt.Sprintf("%d copper", o.Gold)
	}
	if o.From != 0 {
		out["piece"] = fmt.Sprintf("item %d", o.From)
	}
	if o.Seal != 0 {
		out["seal"] = fmt.Sprintf("seal %d", o.Seal)
	}
	return out
}

// payment writes the whole of it in one line.
func (o *oldItem) payment() string {
	parts := o.parts()
	if len(parts) == 0 {
		return "nothing"
	}
	var out []string
	for _, key := range sortedKeys(parts) {
		out = append(out, parts[key])
	}
	return strings.Join(out, " + ")
}

// lostTo names the parts the item is got for that now has none of: "honor",
// "AV marks". A part whose amount changed is not lost.
func (o *oldItem) lostTo(now *oldItem) []string {
	had, has := o.parts(), now.parts()
	var out []string
	for _, key := range sortedKeys(had) {
		if _, ok := has[key]; !ok {
			out = append(out, "its "+had[key])
		}
	}
	return out
}

func sortedInts[V any](m map[int]V) []int {
	keys := make([]int, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Ints(keys)
	return keys
}

func sortedItems(m map[int]*item) []int { return sortedInts(m) }
