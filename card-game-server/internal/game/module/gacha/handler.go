package gacha

import (
	"card-game-server/internal/game/reward"
	"fmt"

	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func (m *Module) pick(drops []config.Drop, pity bool) (config.Drop, error) {
	var total int64
	for _, d := range drops {
		if !pity || d.PityTarget {
			total += int64(d.Weight)
		}
	}
	n, err := m.roll(total)
	if err != nil {
		return config.Drop{}, err
	}
	for _, d := range drops {
		if pity && !d.PityTarget {
			continue
		}
		n -= int64(d.Weight)
		if n < 0 {
			return d, nil
		}
	}
	return config.Drop{}, fmt.Errorf("empty drop pool")
}

func (m *Module) draw(s *repo.PlayerState, q *pb.GachaDrawReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	p, ok := cfg.Pool(q.PoolId)
	if !ok {
		return nil, errcode.ERR_GACHA_POOL_NOT_FOUND
	}
	cost := int64(p.SingleCost)
	switch q.Count {
	case 1:
	case 10:
		cost = int64(p.TenCost)
	default:
		return nil, errcode.ERR_INVALID_DRAW_COUNT
	}
	balance := &s.Diamond
	if p.Currency == "gold" {
		balance = &s.Gold
	}
	if *balance < cost {
		return nil, errcode.ERR_CURRENCY_NOT_ENOUGH
	}
	resp := &pb.GachaDrawResp{PityCount: s.Pity[p.ID], Balance: *balance - cost}
	for i := int32(0); i < q.Count; i++ {
		d, err := m.pick(p.Drops, resp.PityCount >= p.Pity-1)
		if err != nil {
			return nil, errcode.ERR_INTERNAL
		}
		resp.PityCount++
		if d.PityTarget {
			resp.PityCount = 0
		}
		resp.Drops = append(resp.Drops, &pb.Item{ItemId: d.FragmentID, Count: int64(d.Count)})
	}
	reason := fmt.Sprintf("gacha:%d", p.ID)
	*balance = resp.Balance
	s.Record(reason, p.Currency, -cost, *balance)
	s.Pity[p.ID] = resp.PityCount
	for _, d := range resp.Drops {
		s.Items[d.ItemId] += d.Count
		s.Record(reason, fmt.Sprintf("item:%d", d.ItemId), d.Count, s.Items[d.ItemId])
	}
	pass := cfg.Pass()
	reward.AddExp(s, pass, pass.Gacha*int64(q.Count), "gacha")
	return resp, errcode.OK
}
