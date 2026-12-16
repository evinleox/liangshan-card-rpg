package campaign

import (
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"context"
	"testing"
)

func TestChapter(t *testing.T) {
	h := modtest.New(t)
	cmd := pb.CmdID_CMD_PVE_CHALLENGE_REQ
	q := &pb.PveChallengeReq{StageId: 2}
	h.CheckGate(New(h.C), cmd, q)
	h.Call(cmd, q, errcode.ERR_STAGE_LOCKED)
	s := h.State()
	if len(s.Heroes) != 1 || len(s.Equips) != 1 || s.Equips[s.Heroes[1002].EquipUids[0]].CfgId != 4002 {
		t.Fatal(s)
	}
	for i, n := range []int{1, 2, 3, 5, 9} {
		q.StageId = int32(i + 1)
		out := h.Call(cmd, q, 0).(*pb.PveChallengeResp)
		if !out.Report.AttackerWon || len(out.Report.Defender.Units) != n || len(out.Report.Attacker.Units) != i+1 || out.Report.TotalDamage == 0 || out.MaxStageId != q.StageId+1 {
			t.Fatal(i, out.MaxStageId)
		}
		s = h.State()
		if i < 4 {
			id := []int32{1001, 1007, 1008, 1005}[i]
			if len(s.Heroes) != i+2 || len(s.Equips) != i+2 || s.Equips[s.Heroes[id].EquipUids[0]].ExclusiveHeroId != id {
				t.Fatal(i, s)
			}
		} else if s.Diamond != 5700 || len(s.Equips) != 6 {
			t.Fatal(s)
		}
	}
	for _, team := range s.Formations {
		for i, id := range []int32{1002, 1007, 1001, 1005, 1008} {
			if team.Members[i].HeroId != id {
				t.Fatal(team)
			}
		}
	}
	q.StageId = 1
	v := h.Call(cmd, q, 0).(*pb.PveChallengeResp)
	if v.Rewards[0].Kind != "gold" || v.MaxStageId != 6 || h.State().Pass.Exp != 600 {
		t.Fatal(v.Rewards)
	}
}
func TestDuplicateHero(t *testing.T) {
	h := modtest.New(t)
	s := attr.NewPlayer(1, h.C)
	spec, _ := h.C.Hero(1001)
	s.Heroes[1001] = attr.NewHero(spec)
	attr.RecalcAttr(s.Heroes[1001], s.Equips, h.C)
	if err := h.DB.Save(context.Background(), s); err != nil {
		t.Fatal(err)
	}
	q := &pb.PveChallengeReq{StageId: 1}
	cmd := pb.CmdID_CMD_PVE_CHALLENGE_REQ
	h.CheckGate(New(h.C), cmd, q)
	r := h.Call(cmd, q, 0).(*pb.PveChallengeResp).Rewards[0]
	if r.Kind != "fragment" || r.Count != 30 || h.State().Items[201001] != 30 {
		t.Fatal(r)
	}
}
