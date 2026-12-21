package quest

import (
	"card-game-server/internal/game/reward"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
	"math"
	"time"
)

type Module struct {
	cfg config.Source
	now func() time.Time
}

func New(c config.Source, now func() time.Time) *Module { return &Module{c, now} }
func (*Module) Name() string                            { return "quest" }
func (m *Module) Register(r *router.Router) {
	router.Bind(r, pb.CmdID_CMD_QUEST_LIST_REQ, m.list)
	router.Bind(r, pb.CmdID_CMD_QUEST_CLAIM_REQ, m.claim)
	router.Bind(r, pb.CmdID_CMD_QUEST_CHEST_CLAIM_REQ, m.chest)
	r.OnSuccess(func(s *repo.PlayerState, id pb.CmdID, q, v proto.Message) func(proto.Message) {
		if r.Enabled(m.Name()) {
			m.track(s, id, q)
		}
		return nil
	})
}
func (m *Module) state(s *repo.PlayerState, c *config.Config) *repo.DailyState {
	day := m.now().In(time.FixedZone("UTC+8", 8*3600)).Format("2006-01-02")
	if s.Daily.Day != day {
		s.Daily = repo.DailyState{Day: day, Progress: map[int32]int32{}, Claimed: map[int32]bool{}, Chests: map[int32]bool{}}
		for _, q := range c.Daily().Quests {
			if q.Event == "login" {
				s.Daily.Progress[q.ID] = 1
			}
		}
	}
	return &s.Daily
}
func (m *Module) track(s *repo.PlayerState, id pb.CmdID, req proto.Message) {
	event := ""
	n := int32(1)
	switch id {
	case pb.CmdID_CMD_AUTH_REQ:
		event = "login"
	case pb.CmdID_CMD_PVE_CHALLENGE_REQ, pb.CmdID_CMD_TOWER_CHALLENGE_REQ:
		event = "campaign"
	case pb.CmdID_CMD_ARENA_CHALLENGE_REQ:
		event = "arena"
	case pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ:
		event = "cross_boss"
	case pb.CmdID_CMD_GACHA_DRAW_REQ:
		event = "gacha"
		n = req.(*pb.GachaDrawReq).Count
	case pb.CmdID_CMD_SYNTHESIZE_HERO_REQ, pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ:
		event = "gacha"
	case pb.CmdID_CMD_SHOP_BUY_REQ:
		event = "shop"
		n = req.(*pb.ShopBuyReq).Count
	default:
		return
	}
	c := m.cfg.Current()
	d := m.state(s, c)
	for _, q := range c.Daily().Quests {
		if q.Event == event {
			d.Progress[q.ID] = int32(min(int64(q.Target), int64(d.Progress[q.ID])+int64(n)))
			return
		}
	}
}
func (m *Module) list(s *repo.PlayerState, _ *pb.QuestListReq) (proto.Message, errcode.Code) {
	c := m.cfg.Current()
	d := m.state(s, c)
	cfg := c.Daily()
	out := &pb.QuestListResp{DayKey: d.Day, Activity: d.Activity}
	for _, q := range cfg.Quests {
		out.Quests = append(out.Quests, &pb.QuestProgress{QuestId: q.ID, Progress: min(d.Progress[q.ID], q.Target), Target: q.Target, Claimed: d.Claimed[q.ID]})
	}
	for _, ch := range cfg.Chests {
		if d.Chests[ch.Threshold] {
			out.ClaimedChests = append(out.ClaimedChests, ch.Threshold)
		}
	}
	return out, 0
}
func (m *Module) claim(s *repo.PlayerState, req *pb.QuestClaimReq) (proto.Message, errcode.Code) {
	c := m.cfg.Current()
	d := m.state(s, c)
	for _, q := range c.Daily().Quests {
		if q.ID != req.QuestId {
			continue
		}
		if d.Claimed[q.ID] {
			return nil, errcode.ERR_ALREADY_CLAIMED
		}
		if d.Progress[q.ID] < q.Target {
			return nil, errcode.ERR_QUEST_INCOMPLETE
		}
		if d.Activity > math.MaxInt32-q.Activity {
			return nil, errcode.ERR_INTERNAL
		}
		rewards, ok := reward.GrantBatch(s, c, "quest", q.Rewards)
		if !ok {
			return nil, errcode.ERR_INTERNAL
		}
		d.Claimed[q.ID] = true
		d.Activity += q.Activity
		s.Record("quest", "activity", int64(q.Activity), int64(d.Activity))
		return &pb.QuestClaimResp{Activity: d.Activity, Rewards: rewards}, 0
	}
	return nil, errcode.ERR_CONFIG_NOT_FOUND
}
func (m *Module) chest(s *repo.PlayerState, req *pb.QuestChestClaimReq) (proto.Message, errcode.Code) {
	c := m.cfg.Current()
	d := m.state(s, c)
	for _, ch := range c.Daily().Chests {
		if ch.Threshold != req.Threshold {
			continue
		}
		if d.Chests[ch.Threshold] {
			return nil, errcode.ERR_ALREADY_CLAIMED
		}
		if d.Activity < ch.Threshold {
			return nil, errcode.ERR_QUEST_INCOMPLETE
		}
		rewards, ok := reward.GrantBatch(s, c, "quest.chest", ch.Rewards)
		if !ok {
			return nil, errcode.ERR_INTERNAL
		}
		d.Chests[ch.Threshold] = true
		return &pb.QuestChestClaimResp{Rewards: rewards}, 0
	}
	return nil, errcode.ERR_CONFIG_NOT_FOUND
}
