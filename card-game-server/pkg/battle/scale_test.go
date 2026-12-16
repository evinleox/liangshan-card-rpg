package battle

import "testing"

func TestRotation(t *testing.T) {
	a, b := fighter(1), fighter(1)
	for i := range a.Normals {
		a.Normals[i] = SkillSpec{ID: int32(11 + i), Target: FrontSingle, Ratio: 10000}
	}
	a.Ultimate.ID = 14
	a.Star = 5
	a.Rarity = "SSR"
	b.Normal = SkillSpec{Target: AllyAll}
	b.Ultimate = b.Normal
	r := duel(a, b)
	for i, id := range []int32{11, 12, 14, 13, 11, 14, 12} {
		e := r.Rounds[i].Events[0]
		if e.SkillID != id {
			t.Fatalf("turn %d: got %d want %d", i, e.SkillID, id)
		}
		if id != 14 && e.Effects[1].Amount != 155 {
			t.Fatal(e)
		}
	}
	b.SPD = 20
	b.Rage = 100
	b.Ultimate = SkillSpec{Target: FrontSingle, Ratio: 10000, Buff: BuffSpec{Type: Stun, Prob: 10000, Duration: 1}}
	r = duel(a, b)
	if r.Rounds[0].Events[1].Kind != "SKIP_STUNNED" || r.Rounds[1].Events[1].SkillID != 11 {
		t.Fatal("stun advanced rotation")
	}
}

func TestScaleSkill(t *testing.T) {
	base := SkillSpec{Ratio: 12500, Buff: BuffSpec{Type: Poison, Prob: 5500, Value: 4000, Duration: 2}}
	for _, tc := range []struct {
		tier         string
		star         int32
		ratio, value int64
		prob         int32
	}{
		{"R", 1, 12500, 4000, 5500}, {"SR", 3, 15625, 5000, 6400}, {"SSR", 5, 19375, 6200, 7300},
	} {
		got := ScaleSkill(base, tc.tier, tc.star)
		if got.Ratio != tc.ratio || got.Buff.Value != tc.value || got.Buff.Prob != tc.prob || got.Buff.Duration != 2 {
			t.Fatal(got)
		}
	}
	base.Buff = BuffSpec{Type: Stun, Prob: 7000}
	if ScaleSkill(base, "SSR", 5).Buff.Prob != 8000 {
		t.Fatal("cap")
	}
	base.Buff = BuffSpec{Type: AtkUp, Value: 2500, Prob: 10000}
	if b := ScaleSkill(base, "SSR", 5).Buff; b.Value != 3875 || b.Prob != 10000 {
		t.Fatal(b)
	}
}
func TestTotalDamage(t *testing.T) {
	a, b := fighter(1), fighter(1)
	a.Rage = 100
	a.Ultimate.Target = EnemyAll
	a.Ultimate.Buff = BuffSpec{Type: Poison, Duration: 2, Prob: 10000, Value: 4000}
	b.HP = 215
	c := fighter(2)
	c.HP = 25
	r := Run(BattleInput{Seed: 7, Attackers: []UnitSnap{a}, Defenders: []UnitSnap{b, c}})
	if !r.AttackerWon || len(r.Rounds) != 2 || r.TotalDamage != 240 {
		t.Fatal(r.TotalDamage)
	}
	a.HP = 1
	b.SPD = 999
	if r := duel(a, b); r.TotalDamage != 0 || r.AttackerWon {
		t.Fatal(r.TotalDamage)
	}
}
func TestOpeningBuff(t *testing.T) {
	a, b := fighter(1), fighter(1)
	a.StartBuffs = []BuffSpec{{Type: AtkUp, Value: 1500, Duration: 2}, {Type: AtkUp, Value: 2000, Duration: 2}}
	b.Normal = SkillSpec{Target: AllyAll}
	b.Ultimate = b.Normal
	r := duel(a, b)
	for i, want := range []int64{135, 135, 200} {
		ev := r.Rounds[i].Events
		if i == 0 {
			ev = ev[2:]
		}
		if ev[0].Effects[1].Amount != want {
			t.Fatal(i, ev)
		}
	}
	r.Attackers[0].StartBuffs[0].Value = 0
	if a.StartBuffs[0].Value != 1500 {
		t.Fatal("alias")
	}
}
