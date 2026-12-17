package campaign

import (
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/combat"
	"card-game-server/internal/game/reward"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"cmp"
	"google.golang.org/protobuf/proto"
	"slices"
)

func (m *Module) challenge(s *repo.PlayerState, q *pb.PveChallengeReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	stage, ok := cfg.Stage(q.StageId)
	if !ok {
		return nil, errcode.ERR_STAGE_NOT_FOUND
	}
	if stage.ID > s.MaxStageID {
		return nil, errcode.ERR_STAGE_LOCKED
	}
	team := attr.Snapshot(s, cfg, pb.FormationType_FORMATION_PVE)
	if len(team.Units) == 0 {
		return nil, errcode.ERR_INVALID_FORMATION
	}
	enemy := &pb.FormationSnap{}
	for _, e := range stage.Enemies {
		enemy.Units = append(enemy.Units, combat.Enemy(cfg, e.HeroID, e.Pos, e.Scale))
	}
	report := combat.Run(cfg, team, enemy)
	out := &pb.PveChallengeResp{Report: report, MaxStageId: s.MaxStageID}
	if !report.AttackerWon {
		return out, errcode.OK
	}
	drops := stage.NormalRewards
	first := stage.ID == s.MaxStageID
	if first {
		drops = stage.FirstRewards
		s.MaxStageID++
		out.MaxStageId = s.MaxStageID
	}
	before := s.LastEquipUID
	for _, r := range drops {
		item := reward.Grant(s, cfg, "campaign", r, 1)
		if item == nil {
			return nil, errcode.ERR_INTERNAL
		}
		out.Rewards = append(out.Rewards, item)
	}
	if first {
		for _, r := range drops {
			if r.Kind == "hero" {
				m.guide(s, r.ID, before)
			}
		}
	}
	pass := cfg.Pass()
	reward.AddExp(s, pass, pass.Campaign, "campaign")
	return out, errcode.OK
}

// Only use empty slots. Never displace a player's chosen unit or weapon.
func (m *Module) guide(s *repo.PlayerState, id int32, before int64) {
	cfg := m.cfg.Current()
	spec, _ := cfg.Hero(id)
	h := s.Heroes[id]
	if h.EquipUids[0] == 0 {
		for uid := before + 1; uid <= s.LastEquipUID; uid++ {
			e := s.Equips[uid]
			if e != nil && e.ExclusiveHeroId == id && e.OwnerHeroId == 0 {
				h.EquipUids[0] = uid
				e.OwnerHeroId = id
				attr.RecalcAttr(h, s.Equips, cfg)
				break
			}
		}
	}
	for _, f := range s.Formations {
		var used [6]bool
		present := false
		for _, p := range f.Members {
			used[p.Pos] = true
			present = present || p.HeroId == id
		}
		if present || len(f.Members) >= 5 {
			continue
		}
		pos := spec.GuidePos
		if pos < 1 || pos > 5 || used[pos] {
			pos = 1
			for used[pos] {
				pos++
			}
		}
		f.Members = append(f.Members, &pb.Position{HeroId: id, Pos: pos})
		slices.SortFunc(f.Members, func(a, b *pb.Position) int { return cmp.Compare(a.Pos, b.Pos) })
	}
}
