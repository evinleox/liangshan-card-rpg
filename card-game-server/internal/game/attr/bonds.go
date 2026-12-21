package attr

import (
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

func active(ids map[int32]bool, b config.Bond) bool {
	for _, id := range b.HeroIDs {
		if !ids[id] {
			return false
		}
	}
	return true
}

func Bonds(s *repo.PlayerState, c *config.Config) []*pb.BondInfo {
	ids := map[int32]bool{}
	for _, p := range s.Formations[pb.FormationType_FORMATION_PVE].GetMembers() {
		ids[p.HeroId] = s.Heroes[p.HeroId] != nil
	}
	var out []*pb.BondInfo
	for _, b := range c.Bonds() {
		out = append(out, &pb.BondInfo{BondId: b.ID, Name: b.Name, HeroIds: b.HeroIDs, Pct: stats(b.Pct), StartRage: b.StartRage, Active: active(ids, b)})
	}
	return out
}

// ApplyBonds operates only on fresh snapshots. Sum basis points before rounding.
func ApplyBonds(snap *pb.FormationSnap, c *config.Config) {
	ids := map[int32]bool{}
	for _, u := range snap.Units {
		ids[u.HeroId] = true
	}
	var pct config.Attr
	var rage int32
	for _, b := range c.Bonds() {
		if active(ids, b) {
			pct.HP += b.Pct.HP
			pct.ATK += b.Pct.ATK
			pct.DEF += b.Pct.DEF
			pct.SPD += b.Pct.SPD
			rage += b.StartRage
		}
	}
	for _, u := range snap.Units {
		a := u.Attr
		a.Hp = a.Hp * int64(10000+pct.HP) / 10000
		a.Atk = a.Atk * int64(10000+pct.ATK) / 10000
		a.Def = a.Def * int64(10000+pct.DEF) / 10000
		a.Spd = a.Spd * int64(10000+pct.SPD) / 10000
		u.Rage = min(100, u.Rage+rage)
	}
}
