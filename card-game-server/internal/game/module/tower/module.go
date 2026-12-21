package tower

import (
	"context"
	"time"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/combat"
	"card-game-server/internal/game/reward"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

type Module struct {
	cfg   config.Source
	now   func() time.Time
	board repo.TowerBoard
}

func New(c config.Source, now func() time.Time) *Module { return &Module{cfg: c, now: now} }
func (*Module) Name() string                            { return "tower" }
func (m *Module) Register(r *router.Router) {
	m.board = r.TowerBoard()
	router.BindQuery(r, pb.CmdID_CMD_TOWER_INFO_REQ, m.info)
	router.BindQuery(r, pb.CmdID_CMD_TOWER_RANK_REQ, m.rank)
	router.BindDurable(r, pb.CmdID_CMD_TOWER_CHALLENGE_REQ, m.challenge)
	router.BindDurable(r, pb.CmdID_CMD_TOWER_SWEEP_REQ, m.sweep)
}

func preview(rs []config.Reward) []*pb.Reward {
	var out []*pb.Reward
	for _, r := range rs {
		out = append(out, reward.Item(r))
	}
	return out
}

// Preserve first occurrence order for identical previews and settlement.
func drops(c *config.Config, top int32) []config.Reward {
	var out []config.Reward
	indices := map[config.Reward]int{}
	for i := int32(1); i <= top; i++ {
		f, _ := c.TowerFloor(i)
		for _, r := range f.SweepRewards {
			key := config.Reward{Kind: r.Kind, ID: r.ID}
			if idx, ok := indices[key]; ok {
				out[idx].Count += r.Count
			} else {
				indices[key] = len(out)
				out = append(out, r)
			}
		}
	}
	return out
}

func (m *Module) info(s *repo.PlayerState, _ *pb.TowerInfoReq) (proto.Message, errcode.Code) {
	c := m.cfg.Current()
	t := s.Tower
	out := &pb.TowerInfoResp{MaxFloor: t.MaxFloor, TotalFloors: c.TowerFloors(), SweptToday: t.Swept && t.SweepDay == reward.Day(m.now()), SweepPreview: preview(drops(c, t.MaxFloor))}
	if f, ok := c.TowerFloor(t.MaxFloor + 1); ok {
		out.NextFloor = &pb.TowerFloorPreview{Floor: f.Floor, Name: f.Name, IsBoss: f.IsBoss, BossHeroId: f.BossHeroID, RecommendPower: f.RecommendPower, FirstRewards: preview(f.FirstRewards), SweepRewards: preview(f.SweepRewards)}
	}
	if t.MaxFloor > 0 {
		if m.board == nil {
			return nil, errcode.ERR_INTERNAL
		}
		_, mine, err := m.board.TowerRank(context.Background(), s.UID, 0)
		if err != nil {
			return nil, errcode.ERR_INTERNAL
		}
		out.MyRank = mine
	}
	return out, errcode.OK
}

func (m *Module) challenge(s *repo.PlayerState, q *pb.TowerChallengeReq) (proto.Message, errcode.Code) {
	c := m.cfg.Current()
	f, ok := c.TowerFloor(q.Floor)
	if !ok || q.Floor != s.Tower.MaxFloor+1 {
		return nil, errcode.ERR_TOWER_FLOOR_LOCKED
	}
	a := attr.Snapshot(s, c, pb.FormationType_FORMATION_PVE)
	if len(a.Units) == 0 {
		return nil, errcode.ERR_INVALID_FORMATION
	}
	d := new(pb.FormationSnap)
	for _, e := range f.Enemies {
		d.Units = append(d.Units, combat.Enemy(c, e.HeroID, e.Pos, e.Scale))
	}
	out := &pb.TowerChallengeResp{Report: combat.Run(c, a, d), MaxFloor: s.Tower.MaxFloor}
	if out.Report.AttackerWon {
		rewards, ok := reward.GrantBatch(s, c, "tower.first", f.FirstRewards)
		if !ok {
			return nil, errcode.ERR_INTERNAL
		}
		s.Tower.MaxFloor = f.Floor
		s.Tower.ReachedAt = m.now().UnixNano()
		out.MaxFloor = f.Floor
		out.Rewards = rewards
	}
	return out, errcode.OK
}

func (m *Module) sweep(s *repo.PlayerState, _ *pb.TowerSweepReq) (proto.Message, errcode.Code) {
	t := &s.Tower
	if t.MaxFloor < 1 {
		return nil, errcode.ERR_TOWER_NO_CLEAR_FLOOR
	}
	day := reward.Day(m.now())
	if t.Swept && t.SweepDay == day {
		return nil, errcode.ERR_TOWER_ALREADY_SWEPT
	}
	c := m.cfg.Current()
	rewards, ok := reward.GrantBatch(s, c, "tower.sweep", drops(c, t.MaxFloor))
	if !ok {
		return nil, errcode.ERR_INTERNAL
	}
	t.Swept = true
	t.SweepDay = day
	return &pb.TowerSweepResp{SweptFloors: t.MaxFloor, Rewards: rewards, SweptToday: true}, errcode.OK
}
func (m *Module) rank(s *repo.PlayerState, q *pb.TowerRankReq) (proto.Message, errcode.Code) {
	if m.board == nil {
		return nil, errcode.ERR_INTERNAL
	}
	limit := int(q.Limit)
	if limit <= 0 || limit > 100 {
		limit = 100
	}
	entries, mine, err := m.board.TowerRank(context.Background(), s.UID, limit)
	if err != nil {
		return nil, errcode.ERR_INTERNAL
	}
	return &pb.TowerRankResp{Entries: entries, MyRank: mine}, errcode.OK
}
