package battle

import (
	"bytes"
	"encoding/json"
	"testing"
)

func fighter(pos int32) UnitSnap {
	return UnitSnap{Pos: pos, HP: 50000, ATK: 100, SPD: 10, Normal: SkillSpec{ID: 1, Target: FrontSingle, Ratio: 10000}, Ultimate: SkillSpec{ID: 2, Target: FrontSingle, Ratio: 20000}}
}
func duel(a, b UnitSnap) BattleReport { return Run(BattleInput{77, []UnitSnap{a}, []UnitSnap{b}}) }
func encode(t *testing.T, v any) []byte {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return b
}
func TestReplay(t *testing.T) {
	a := fighter(1)
	a.Ultimate.Buff = BuffSpec{Poison, 5000, 2, 4000}
	in := BattleInput{42, []UnitSnap{a}, []UnitSnap{fighter(1)}}
	before := encode(t, in)
	first := Run(in)
	want := encode(t, first)
	first.Attackers[0].HP = 1
	first.Defenders[0].HP = 1
	for i := 0; i < 100; i++ {
		if !bytes.Equal(want, encode(t, Run(in))) {
			t.Fatalf("replay %d differs", i)
		}
	}
	if !bytes.Equal(before, encode(t, in)) {
		t.Fatal("input mutated")
	}
	in.Seed++
	other := Run(in)
	if bytes.Equal(encode(t, first.Rounds), encode(t, other.Rounds)) {
		t.Fatal("seed did not change rolls")
	}
}
func TestRage(t *testing.T) {
	r := duel(fighter(1), fighter(1))
	for i, want := range [][]int32{{50, 25, 75, 75}, {100, 100, 0, 100}, {0, 25, 75, 25}} {
		events := r.Rounds[i].Events
		got := []int32{events[0].Effects[0].RageAfter, events[0].Effects[1].RageAfter, events[1].Effects[0].RageAfter, events[1].Effects[1].RageAfter}
		for j, v := range want {
			if got[j] != v {
				t.Fatalf("round %d: %v", i+1, got)
			}
		}
	}
	if r.Rounds[1].Events[1].Kind != "ULTIMATE" || r.Rounds[2].Events[0].SkillID != 2 {
		t.Fatal("ultimate missing")
	}
}

func TestStun(t *testing.T) {
	for _, spd := range []int64{9, 11} {
		a := fighter(1)
		a.SPD = spd
		a.Rage = 100
		a.Ultimate.Buff = BuffSpec{Stun, 10000, 1, 0}
		r := duel(a, fighter(1))
		round := 0
		if spd == 9 {
			round = 1
		}
		events := r.Rounds[round].Events
		if events[1-round].Kind != "SKIP_STUNNED" || events[len(events)-1].Kind != "BUFF_REMOVE" {
			t.Fatal(events)
		}
		if r.Rounds[round+1].Events[1-round].Kind == "SKIP_STUNNED" {
			t.Fatal("stun did not expire")
		}
	}
}

func TestPoison(t *testing.T) {
	a, b := fighter(1), fighter(1)
	a.Rage = 100
	a.Ultimate.Buff = BuffSpec{Poison, 10000, 2, 4000}
	// Keep the caster from gaining hit rage and refreshing the status early.
	b.Normal = SkillSpec{Target: AllyAll}
	b.Ultimate = b.Normal
	b.DEF = 100000
	r := duel(a, b)
	for _, n := range []int{1, 2} {
		e := r.Rounds[n].Events[0]
		if e.Kind != "POISON" || e.Effects[0].Amount != 40 {
			t.Fatal(e)
		}
	}
	if r.Rounds[3].Events[0].Kind == "POISON" {
		t.Fatal("extra tick")
	}
	b.HP = 41
	r = duel(a, b)
	if !r.AttackerWon || len(r.Rounds) != 2 || len(r.Rounds[1].Events) != 1 || r.Rounds[1].Events[0].Effects[1].Kind != "DEATH" {
		t.Fatal("poison death did not stop combat")
	}
}
func TestAtkUp(t *testing.T) {
	a := fighter(1)
	a.Rage = 100
	a.Ultimate = SkillSpec{ID: 3, Target: AllyAll, Buff: BuffSpec{AtkUp, 10000, 2, 2500}}
	b := fighter(1)
	b.SPD = 1
	b.Normal = SkillSpec{Target: AllyAll}
	b.Ultimate = b.Normal
	r := Run(BattleInput{1, []UnitSnap{fighter(2), a}, []UnitSnap{b}})
	if len(r.Rounds[0].Events[0].Effects) != 3 {
		t.Fatal("expected both allies")
	}
	for i, want := range []int64{125, 125, 200} {
		e := r.Rounds[i].Events[1]
		if e.Effects[1].Amount != want {
			t.Fatalf("round %d: %+v", i+1, e)
		}
	}
	if r.Rounds[1].Events[3].Kind != "BUFF_REMOVE" {
		t.Fatal("missing removal")
	}
}
func TestTimeout(t *testing.T) {
	a := fighter(1)
	a.ATK = 1
	a.DEF = 999999
	r := duel(a, a)
	if len(r.Rounds) != 20 || !r.Timeout || r.AttackerWon || r.Rounds[19].Events[0].Effects[1].Amount != 1 {
		t.Fatal("timeout or minimum damage")
	}
}
func TestOrderAndTargets(t *testing.T) {
	a, b, c := fighter(1), fighter(2), fighter(3)
	b.HP = 300
	c.HP = 300
	a.Normal.Target = LowestHP
	r := Run(BattleInput{1, []UnitSnap{fighter(2), a}, []UnitSnap{c, b, fighter(1)}})
	ev := r.Rounds[0].Events
	for i, ref := range []UnitRef{{true, 1}, {true, 2}, {false, 1}, {false, 2}, {false, 3}} {
		if ev[i].Actor != ref {
			t.Fatal(ev)
		}
	}
	if ev[0].Effects[1].Target.Pos != 2 || ev[1].Effects[1].Target.Pos != 1 {
		t.Fatal(ev)
	}
	if damage(310, 155, 10500) != 162 {
		t.Fatal("damage rounding")
	}
}
func TestTeamSizes(t *testing.T) {
	for _, n := range []int32{5, 9} {
		var in BattleInput
		for i := n; i > 0; i-- {
			if i <= 5 {
				a := fighter(i)
				a.Rage = 100
				a.Ultimate.Target = EnemyAll
				in.Attackers = append(in.Attackers, a)
			}
			d := fighter(i)
			d.HP = 850
			in.Defenders = append(in.Defenders, d)
		}
		r := Run(in)
		if !r.AttackerWon || r.Timeout || len(r.Rounds) != 1 || len(r.Rounds[0].Events) != 5 {
			t.Fatalf("5v%d result", n)
		}
		for i, e := range r.Rounds[0].Events[0].Effects[1:] {
			if e.Target.Pos != int32(i+1) {
				t.Fatal(e)
			}
		}
		if len(r.Rounds[0].Events[0].Effects) != int(n+1) {
			t.Fatal("missing AoE target")
		}
	}
}
