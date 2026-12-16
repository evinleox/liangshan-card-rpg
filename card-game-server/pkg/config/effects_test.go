package config

import "testing"

func TestEffectValidation(t *testing.T) {
	hit := Effect{Kind: "DAMAGE", Target: "TARGET_ENEMY_ALL", Ratio: 10000}
	for _, tc := range []struct {
		effect Effect
		ok     bool
	}{
		{hit, true},
		{Effect{Kind: "SHIELD", Target: "TARGET_SELF", Value: 150}, true},
		{Effect{Kind: "SHIELD", Target: "TARGET_SELF", Value: 150, Ratio: 200}, false},
		{Effect{Kind: "ADD_RAGE", Target: "TARGET_ENEMY_ALL", Value: -40}, true},
		{Effect{Kind: "ADD_RAGE", Target: "TARGET_ALLY_ALL", Value: 30}, true},
		{Effect{Kind: "ADD_RAGE", Target: "TARGET_ALLY_ALL"}, false},
		{Effect{Kind: "CLEANSE", Target: "TARGET_SELF", Value: 2}, true},
		{Effect{Kind: "CLEANSE", Target: "TARGET_SELF", Value: -1}, false},
		{Effect{Kind: "CLEANSE", Target: "TARGET_ENEMY_ALL", Value: 1}, false},
		{Effect{Kind: "HEAL", Target: "TARGET_SELF", Ratio: 2000, Prob: 10001}, false},
		{Effect{Kind: "LIFESTEAL", Target: "TARGET_ALLY_ALL", Ratio: 2000}, false},
		{Effect{Kind: "BUFF", Target: "TARGET_SELF", Buff: &Buff{Type: "POISON", Value: 1, Duration: 1, Prob: 10000}}, false},
		{Effect{Kind: "BUFF", Target: "TARGET_LOWEST_HP", Buff: &Buff{Type: "STUN", Duration: 1, Prob: 0}}, false},
	} {
		s := Skill{Name: "test", Effects: []Effect{hit, tc.effect}}
		if s.valid() != tc.ok {
			t.Errorf("invalid result for %+v", tc.effect)
		}
	}
	if !(Skill{Name: "test", Target: "TARGET_FRONT_SINGLE", Effects: []Effect{{Kind: "DAMAGE", Ratio: 10000}, {Kind: "LIFESTEAL", Ratio: 3000}}}).valid() {
		t.Fatal("default targeting")
	}
	if (Skill{Name: "test", Effects: []Effect{{Kind: "LIFESTEAL", Target: "TARGET_SELF", Ratio: 5000}, hit}}).valid() {
		t.Fatal("lifesteal before damage")
	}
}

func TestEffectSnapshotIsolation(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	s, _ := c.Skill(10104)
	s.Effects[0].Ratio = 0
	s.Effects[1].Buff.Value = 0
	s.Buff.Prob = 0
	again, _ := c.Skill(10104)
	if again.Effects[0].Ratio != 13000 || again.Effects[1].Buff.Value != 3500 || again.Effects[1].Buff.Prob != 5000 {
		t.Fatal("mutable effects", again)
	}
}
