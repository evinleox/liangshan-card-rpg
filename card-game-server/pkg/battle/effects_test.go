package battle

import (
	"bytes"
	"encoding/json"
	"slices"
	"sync"
	"testing"
)

func atomicSkill(e ...EffectSpec) SkillSpec { return SkillSpec{ID: 7, Effects: e} }
func statusEffect(target, kind string, value int64) EffectSpec {
	return EffectSpec{Kind: Buff, Target: target, Buff: BuffSpec{Type: kind, Duration: 2, Value: value, Prob: 10000}}
}

func TestDamageShieldLifestealHeal(t *testing.T) {
	a, b, c := fighter(1), fighter(1), fighter(2)
	a.HP = 200
	b.SPD = 20
	b.HP = 40
	c.HP = 15
	b.Normal = atomicSkill(EffectSpec{Kind: Damage, Target: FrontSingle, Ratio: 10000}, EffectSpec{Kind: Shield, Target: Self, Value: 60})
	a.Normal = atomicSkill(EffectSpec{Kind: Damage, Target: EnemyAll, Ratio: 10000},
		EffectSpec{Kind: Lifesteal, Target: Self, Ratio: 5000}, EffectSpec{Kind: Heal, Target: AllyAll, Ratio: 10000})
	r := Run(BattleInput{Seed: 42, Attackers: []UnitSnap{a}, Defenders: []UnitSnap{b, c}})
	if r.TotalDamage != 55 || !r.AttackerWon {
		t.Fatal(r.TotalDamage, r.AttackerWon)
	}
	events := r.Rounds[0].Events
	if shield := events[0].Effects[2]; shield.Kind != Shield || shield.Amount != 60 || shield.HPAfter != 40 {
		t.Fatal(shield)
	}
	logs := events[1].Effects
	if len(logs) != 7 || logs[1].RageAfter != 75 || logs[5].HPAfter != 127 || logs[6].HPAfter != 200 {
		t.Fatal(logs)
	}
	for i, want := range []struct {
		kind   string
		amount int64
	}{{Damage, 40}, {"DEATH", 0}, {Damage, 15}, {"DEATH", 0}, {Heal, 27}, {Heal, 73}} {
		if e := logs[i+1]; e.Kind != want.kind || e.Amount != want.amount {
			t.Fatal(i, e)
		}
	}
}

func TestShieldAbsorptionAndExpiry(t *testing.T) {
	a, b := fighter(1), fighter(1)
	a.Normal = atomicSkill(EffectSpec{Kind: Shield, Target: Self, Ratio: 15000, Duration: 1})
	a.Normals = [3]SkillSpec{a.Normal, {ID: 8, Target: AllyAll}, {ID: 9, Target: AllyAll}}
	r := duel(a, b)
	hit := r.Rounds[0].Events[1].Effects[1]
	if hit.Amount != 0 || hit.HPAfter != a.HP || hit.RageAfter != 75 {
		t.Fatal(hit)
	}
	if hit = r.Rounds[1].Events[1].Effects[1]; hit.Amount != 100 {
		t.Fatal("expired shield", hit)
	}
	a.Normal.Effects[0].Duration = 0
	b.Normal = atomicSkill(statusEffect(FrontSingle, Poison, 20000))
	r = duel(a, b)
	tick := r.Rounds[1].Events[0]
	if tick.Kind != Poison || tick.Effects[0].Amount != 50 {
		t.Fatal(tick)
	}
}

func TestCleanseAndRage(t *testing.T) {
	a, b, c := fighter(1), fighter(1), fighter(2)
	b.SPD = 30
	c.SPD = 20
	a.StartBuffs = []BuffSpec{{Type: AtkUp, Value: 2000, Duration: 3}}
	b.Normal = atomicSkill(statusEffect(FrontSingle, Stun, 0), statusEffect(FrontSingle, Poison, 4000))
	c.Normal = atomicSkill(EffectSpec{Kind: Cleanse, Target: AllyAll, Value: 1},
		EffectSpec{Kind: AddRage, Target: AllyAll, Value: 120}, EffectSpec{Kind: AddRage, Target: EnemyAll, Value: -90},
		EffectSpec{Kind: Cleanse, Target: AllyAll, Value: 2})
	r := Run(BattleInput{Seed: 1, Attackers: []UnitSnap{a, c}, Defenders: []UnitSnap{b}})
	events := r.Rounds[0].Events
	logs := events[2].Effects
	if len(logs) != 6 || logs[1].Kind != "BUFF_REMOVE" || logs[1].Buff != Stun || logs[5].Kind != "BUFF_REMOVE" || logs[5].Buff != Poison {
		t.Fatal(logs)
	}
	for i, want := range []int32{100, 100, 0} {
		if v := logs[i+2]; v.Kind != "RAGE" || v.RageAfter != want {
			t.Fatal(v)
		}
	}
	if e := events[3]; e.Kind != "ULTIMATE" || e.Effects[1].Amount != 240 {
		t.Fatal("cleanse removed positive buff or left stun", e)
	}
	if r.Rounds[1].Events[0].Kind == Poison {
		t.Fatal("cleansed poison ticked")
	}
}

func TestBuffAndMultiHitOrder(t *testing.T) {
	a, b, c := fighter(1), fighter(1), fighter(2)
	b.HP = 5
	a.Normal = atomicSkill(statusEffect(Self, AtkUp, 2500), EffectSpec{Kind: Damage, Target: FrontSingle, Ratio: 10000},
		statusEffect(FrontSingle, Stun, 0), EffectSpec{Kind: Damage, Target: EnemyAll, Ratio: 10000})
	r := Run(BattleInput{Seed: 5, Attackers: []UnitSnap{a}, Defenders: []UnitSnap{b, c}})
	logs := r.Rounds[0].Events[0].Effects
	if len(logs) != 5 || logs[1].Kind != "BUFF_APPLY" || logs[2].Amount != 5 || logs[3].Kind != "DEATH" || logs[4].Amount != 125 || logs[4].Target.Pos != 2 {
		t.Fatal(logs)
	}
}

func TestLegacyTargetOrderAndRNG(t *testing.T) {
	a, b, c := fighter(1), fighter(1), fighter(2)
	a.Normal = SkillSpec{ID: 1, Target: EnemyAll, Ratio: 10000, Buff: BuffSpec{Type: Stun, Duration: 1, Prob: 10000}}
	r := Run(BattleInput{Seed: 1, Attackers: []UnitSnap{a}, Defenders: []UnitSnap{b, c}})
	logs := r.Rounds[0].Events[0].Effects
	for i, k := range []string{"RAGE", Damage, "BUFF_APPLY", Damage, "BUFF_APPLY"} {
		if logs[i].Kind != k {
			t.Fatal(logs)
		}
	}
	a.Normal.Target = FrontSingle
	a.Normal.Buff.Prob = 4000
	original := duel(a, b)
	a.Normal.Effects = legacyEffects(a.Normal)
	if !bytes.Equal(encode(t, original.Rounds), encode(t, duel(a, b).Rounds)) {
		t.Fatal("legacy rolls changed")
	}
}

func TestScaleEffects(t *testing.T) {
	base := atomicSkill(EffectSpec{Kind: Damage, Ratio: 12000}, EffectSpec{Kind: Heal, Ratio: 3000},
		EffectSpec{Kind: Shield, Value: 100, Duration: 2}, EffectSpec{Kind: Lifesteal, Ratio: 4000},
		EffectSpec{Kind: Cleanse, Value: 2}, EffectSpec{Kind: AddRage, Value: -20}, statusEffect(EnemyAll, Poison, 3000))
	base.Effects[6].Buff.Prob = 7000
	original := slices.Clone(base.Effects)
	got := ScaleSkill(base, "SSR", 5).Effects
	if got[0].Ratio != 18600 || got[1].Ratio != 4650 || got[2].Value != 155 || got[2].Duration != 2 || got[3].Ratio != 6200 || got[4].Value != 3 || got[5].Value != -31 || got[6].Buff.Value != 4650 || got[6].Buff.Prob != 8000 {
		t.Fatal(got)
	}
	if !slices.Equal(original, base.Effects) {
		t.Fatal("mutated base")
	}
}

func TestRegistryAndConcurrentReplay(t *testing.T) {
	a, b := fighter(1), fighter(1)
	a.Normal = atomicSkill(EffectSpec{Kind: "BONUS", Target: Self, Value: 10}, EffectSpec{Kind: Damage, Target: EnemyAll, Ratio: 13000}, statusEffect(EnemyAll, Poison, 3500), EffectSpec{Kind: Lifesteal, Ratio: 3000})
	a.Normal.Effects[2].Buff.Prob = 5000
	a.Normals = [3]SkillSpec{a.Normal, a.Normal, a.Normal}
	a.Ultimate = a.Normal
	in := BattleInput{Seed: 42, Attackers: []UnitSnap{a}, Defenders: []UnitSnap{b}}
	before := encode(t, in)
	reg := RegisterEffect("BONUS", func(c EffectContext, e EffectSpec) { c.AddRage(e.Value) })
	override := reg.RegisterEffect("BONUS", func(c EffectContext, e EffectSpec) { c.AddRage(-e.Value) })
	if override.Run(in).Rounds[0].Events[0].Effects[1].RageAfter != 40 || Run(in).Rounds[0].Events[0].Effects[1].Kind != Damage {
		t.Fatal("registry leaked")
	}
	first := reg.Run(in)
	if first.Rounds[0].Events[0].Effects[1].RageAfter != 60 {
		t.Fatal("handler not invoked")
	}
	want := encode(t, first)
	first.Attackers[0].Normal.Effects[0].Value = 0
	first.Attackers[0].Ultimate.Effects[1].Ratio = 0
	first.Attackers[0].Normals[1].Effects[2].Buff.Value = 0
	var wg sync.WaitGroup
	for i := 0; i < 10; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < 10; j++ {
				got, err := json.Marshal(reg.Run(in))
				if err != nil || !bytes.Equal(want, got) {
					t.Error("non-deterministic compound replay")
					return
				}
			}
		}()
	}
	wg.Wait()
	if !bytes.Equal(before, encode(t, in)) {
		t.Fatal("input aliased or mutated")
	}
}
func TestLifestealUsesOnlyCurrentCast(t *testing.T) {
	a, b := fighter(1), fighter(1)
	b.SPD = 20
	b.ATK = 300
	a.Normal = atomicSkill(
		EffectSpec{Kind: Damage, Target: FrontSingle, Ratio: 5000},
		EffectSpec{Kind: Damage, Target: FrontSingle, Ratio: 7000},
		EffectSpec{Kind: Lifesteal, Ratio: 5000},
	)
	// Incoming hits fill rage before turn two. Exercise the same chain
	// across a normal cast and the following ultimate.
	a.Ultimate = a.Normal
	r := duel(a, b)
	for _, round := range r.Rounds[:2] {
		effects := round.Events[1].Effects
		last := effects[len(effects)-1]
		if last.Kind != Heal || last.Amount != 60 {
			t.Fatal("cast damage leaked", effects)
		}
	}
}
