package tests

import (
	"card-game-server/internal/game/attr"
	"card-game-server/pkg/battle"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
	"testing"
)

func TestConfiguredBattles(t *testing.T) {
	c, err := config.Load("../configs")
	if err != nil {
		t.Fatal(err)
	}
	unit := func(id, pos, scale int32) battle.UnitSnap {
		h, ok := c.Hero(id)
		if !ok {
			t.Fatal(id)
		}
		scaled := func(x int32) int64 { return int64(x) * int64(scale) / 10000 }
		return attr.BattleUnit(&pb.UnitSnap{
			HeroId: id, Pos: pos, Rarity: h.Rarity, Star: 1,
			Attr:           &pb.Attr{Hp: scaled(h.Base.HP), Atk: scaled(h.Base.ATK), Def: scaled(h.Base.DEF), Spd: scaled(h.Base.SPD)},
			NormalSkillIds: h.NormalSkillIDs, UltimateSkillId: h.UltimateSkillID,
		}, c)
	}
	for _, stage := range []int32{1, 2, 3, 4, 5, 0} {
		var in battle.BattleInput
		ids := []int32{1002, 1001, 1007, 1008, 1005}
		if stage == 0 {
			ids = []int32{1002, 1007, 1004, 1005, 1010}
			for i, id := range ids {
				in.Attackers = append(in.Attackers, unit(id, int32(i+1), 10000))
			}
		} else {
			ids = ids[:stage]
			s := attr.NewPlayer(1, c)
			for _, id := range ids[1:] {
				spec, _ := c.Hero(id)
				h := attr.NewHero(spec)
				weapon, _ := c.Weapon(id)
				e := attr.GrantEquip(s, weapon, "fixture")
				e.OwnerHeroId = id
				h.EquipUids[0] = e.EquipUid
				attr.RecalcAttr(h, s.Equips, c)
				s.Heroes[id] = h
				team := s.Formations[pb.FormationType_FORMATION_PVE]
				team.Members = append(team.Members, &pb.Position{HeroId: id, Pos: spec.GuidePos})
			}
			for _, u := range attr.Snapshot(s, c, pb.FormationType_FORMATION_PVE).Units {
				in.Attackers = append(in.Attackers, attr.BattleUnit(u, c))
			}
		}
		if stage == 0 {
			for i, id := range []int32{1006, 1003, 1001, 1008, 1009} {
				in.Defenders = append(in.Defenders, unit(id, int32(i+1), 10000))
			}
		} else {
			s, ok := c.Stage(stage)
			if !ok {
				t.Fatal(stage)
			}
			for _, e := range s.Enemies {
				in.Defenders = append(in.Defenders, unit(e.HeroID, e.Pos, e.Scale))
			}
		}
		wins, rounds, timeouts := 0, 0, 0
		for seed := int64(0); seed < 100; seed++ {
			in.Seed = seed
			r := battle.Run(in)
			if r.AttackerWon {
				wins++
			}
			if r.Timeout {
				timeouts++
			}
			rounds += len(r.Rounds)
			if stage == 1 && !r.AttackerWon {
				t.Fatalf("starters lost at seed %d", seed)
			}
		}
		t.Logf("stage=%d %dv%d wins=%d timeouts=%d total rounds=%d", stage, len(ids), len(in.Defenders), wins, timeouts, rounds)
		if timeouts == 100 {
			t.Fatal("no elimination in 100 battles")
		}
	}
}
