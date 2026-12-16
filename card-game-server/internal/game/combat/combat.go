// Package combat adapts configuration and protocol snapshots to the pure engine.
package combat

import (
	"card-game-server/internal/game/attr"
	"card-game-server/pkg/battle"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
	"crypto/rand"
	"encoding/binary"
)

func Enemy(c *config.Config, id, pos, scale int32) *pb.UnitSnap {
	h, _ := c.Hero(id)
	stat := func(x int32) int64 { return max(1, int64(x)*int64(scale)/10000) }
	return &pb.UnitSnap{HeroId: id, Pos: pos, Rarity: h.Rarity, Star: 1,
		Attr:          &pb.Attr{Hp: stat(h.Base.HP), Atk: stat(h.Base.ATK), Def: stat(h.Base.DEF), Spd: stat(h.Base.SPD)},
		NormalSkillId: h.NormalSkillIDs[0], NormalSkillIds: h.NormalSkillIDs, UltimateSkillId: h.UltimateSkillID}
}
func ref(v battle.UnitRef) *pb.UnitRef { return &pb.UnitRef{Attacker: v.Attacker, Pos: v.Pos} }
func Run(c *config.Config, a, d *pb.FormationSnap) *pb.BattleReport {
	units := func(team *pb.FormationSnap) []battle.UnitSnap {
		out := make([]battle.UnitSnap, len(team.Units))
		for i, u := range team.Units {
			out[i] = attr.BattleUnit(u, c)
		}
		return out
	}
	var seed [8]byte
	if _, err := rand.Read(seed[:]); err != nil {
		panic(err)
	}
	r := battle.Run(battle.BattleInput{Seed: int64(binary.BigEndian.Uint64(seed[:])), Attackers: units(a), Defenders: units(d)})
	out := &pb.BattleReport{Seed: r.Seed, Attacker: a, Defender: d, AttackerWon: r.AttackerWon, Timeout: r.Timeout, TotalDamage: r.TotalDamage}
	for _, round := range r.Rounds {
		log := &pb.RoundLog{Round: int32(round.Round)}
		for _, e := range round.Events {
			event := &pb.ActionEvent{Kind: e.Kind, SkillId: e.SkillID, Actor: ref(e.Actor)}
			for _, v := range e.Effects {
				event.Effects = append(event.Effects, &pb.EffectLog{Kind: v.Kind, Target: ref(v.Target), Amount: v.Amount, HpAfter: v.HPAfter, RageAfter: v.RageAfter, Buff: v.Buff, Duration: v.Duration})
			}
			log.Events = append(log.Events, event)
		}
		out.Rounds = append(out.Rounds, log)
	}
	return out
}
