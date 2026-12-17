package shop

import (
	"card-game-server/internal/game/reward"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

func purchased(s *repo.PlayerState, g config.Goods, day int64) int64 {
	v := s.Purchases[g.ID]
	if g.LimitType == "daily" && day != v.Day {
		return 0
	}
	return v.Count
}
func (m *Module) list(s *repo.PlayerState, q *pb.ShopListReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	day := reward.Day(m.now())
	if q.Tab != "" && !config.ValidShopTab(q.Tab) {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	out := &pb.ShopListResp{}
	for _, id := range cfg.GoodsIDs() {
		g, _ := cfg.Goods(id)
		if q.Tab != "" && g.Tab != q.Tab {
			continue
		}
		out.Goods = append(out.Goods, &pb.ShopGoods{GoodsId: id, Tab: g.Tab, Name: g.Name, Reward: reward.Item(g.Reward), Currency: g.Currency, Price: g.Price, LimitType: g.LimitType, Limit: g.Limit, Purchased: purchased(s, g, day)})
	}
	return out, errcode.OK
}
func (m *Module) buy(s *repo.PlayerState, q *pb.ShopBuyReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	g, ok := cfg.Goods(q.GoodsId)
	if !ok {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	n := int64(q.Count)
	if n <= 0 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	day := reward.Day(m.now())
	count := purchased(s, g, day)
	if g.LimitType != "none" && n > g.Limit-count {
		return nil, errcode.ERR_PURCHASE_LIMIT_REACHED
	}
	balance := reward.Balance(s, g.Currency)
	if balance == nil {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	if n > *balance/g.Price {
		return nil, errcode.ERR_CURRENCY_NOT_ENOUGH
	}
	cost := n * g.Price
	*balance -= cost
	s.Record("shop", g.Currency, -cost, *balance)
	item := reward.Grant(s, cfg, "shop", g.Reward, n)
	if item == nil {
		return nil, errcode.ERR_INTERNAL
	}
	s.Purchases[g.ID] = repo.Purchase{Count: count + n, Day: day}
	return &pb.ShopBuyResp{Rewards: []*pb.Reward{item}, Balance: *balance, Purchased: count + n}, errcode.OK
}
