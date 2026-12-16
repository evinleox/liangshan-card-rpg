package attr

import (
	"testing"

	"card-game-server/pkg/battle"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

func TestSnapshotAndGrowth(t *testing.T) {
	c, err := config.Load("../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	s := NewPlayer(1, c)
	spec, _ := c.Hero(1001)
	h := NewHero(spec)
	s.Heroes[1001] = h
	s.Formations[pb.FormationType_FORMATION_PVE].Members[0].HeroId = 1001
	h.Star = 5
	h.Rarity = "SSR"
	equip, _ := c.Equip(4001)
	e := NewEquip(7, equip)
	e.OwnerHeroId = h.HeroId
	h.EquipUids[0] = 7
	s.Equips[7] = e
	for i := 0; i < 10; i++ {
		RecalcAttr(h, s.Equips, c)
	}
	if h.Attr.Atk != 592 || h.Power != h.Attr.Hp+10*592+8*h.Attr.Def+5*h.Attr.Spd {
		t.Fatal(h)
	}
	u := Snapshot(s, c, pb.FormationType_FORMATION_PVE).Units[0]
	for _, legacy := range []bool{false, true} {
		if legacy {
			u.NormalSkillIds = nil
			u.NormalSkillId = 1
			u.UltimateSkillId = 101
		}
		v := BattleUnit(u, c)
		if v.Normals[0].ID != 10011 || v.Ultimate.ID != 10014 || v.Ultimate.Buff.Value != 2500 {
			t.Fatal(v)
		}
		if battle.ScaleSkill(v.Ultimate, v.Rarity, v.Star).Buff.Value != 3875 {
			t.Fatal("buff growth")
		}
	}
}
func TestSetTiers(t *testing.T) {
	c, err := config.Load("../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	s := NewPlayer(1, c)
	h := s.Heroes[1002]
	put := func(id int32) *pb.UnitSnap {
		spec, _ := c.Equip(id)
		e := GrantEquip(s, spec, "test")
		e.OwnerHeroId = 1002
		h.EquipUids[e.Slot] = e.EquipUid
		RecalcAttr(h, s.Equips, c)
		return Defense(s, c).Defense.Units[0]
	}
	put(3011)
	u := put(3012)
	if u.Attr.Atk != 338 || u.Attr.Hp != 2775 {
		t.Fatal(u)
	}
	u = put(3013)
	if u.Attr.Atk != 402 || len(u.StartBuffs) != 0 {
		t.Fatal(u)
	}
	put(3014)
	put(3015)
	u = put(3016)
	if u.Attr.Atk != 470 || len(u.StartBuffs) != 1 || u.StartBuffs[0].Duration != 2 {
		t.Fatal(u)
	}
	put(3037)
	put(3038)
	u = put(3039)
	if u.Rage != 50 || u.Attr.Spd != 136 {
		t.Fatal(u)
	}
	for id := int32(3021); id <= 3026; id++ {
		u = put(id)
	}
	// (190 + 25 + 15 + 12) * (10000 + 2000 + 600 + 850) / 10000
	if u.Rage != 100 || len(u.StartBuffs) != 0 || u.Attr.Def != 325 {
		t.Fatal(u)
	}
	put(3047)
	put(3048)
	u = put(3049)
	if u.Rage != 50 || len(u.StartBuffs) != 1 || u.StartBuffs[0].Value != 2000 {
		t.Fatal(u)
	}
}
func TestConfiguredCompoundUltimates(t *testing.T) {
	cfg, err := config.Load("../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		id     int32
		kinds  []string
		last   string
		amount int64
	}{
		{1001, []string{battle.Buff, battle.Heal}, battle.Heal, 75},
		{1002, []string{battle.Damage, battle.Buff, battle.Shield}, battle.Shield, 80},
		{1010, []string{battle.Damage, battle.Buff, battle.Lifesteal}, battle.Heal, 39},
	} {
		h, _ := cfg.Hero(tc.id)
		hero := BattleUnit(&pb.UnitSnap{Pos: 1, HeroId: h.ID, Rage: 100, NormalSkillIds: h.NormalSkillIDs, UltimateSkillId: h.UltimateSkillID, Attr: &pb.Attr{Hp: 500, Atk: 100, Spd: 10}}, cfg)
		if len(hero.Ultimate.Effects) != len(tc.kinds) {
			t.Fatal(hero.Ultimate)
		}
		for i, k := range tc.kinds {
			if hero.Ultimate.Effects[i].Kind != k {
				t.Fatal(hero.Ultimate)
			}
		}
		foe := battle.UnitSnap{Pos: 1, HP: 500, ATK: 100, SPD: 20, Normal: battle.SkillSpec{Target: battle.FrontSingle, Ratio: 10000}}
		report := battle.Run(battle.BattleInput{Seed: 7, Attackers: []battle.UnitSnap{hero}, Defenders: []battle.UnitSnap{foe}})
		ev := report.Rounds[0].Events[1]
		last := ev.Effects[len(ev.Effects)-1]
		if ev.Kind != "ULTIMATE" || last.Kind != tc.last || last.Amount != tc.amount || !last.Target.Attacker {
			t.Fatal(tc.id, ev)
		}
	}
}
