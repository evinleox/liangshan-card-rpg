package shop

import (
	"card-game-server/internal/game/modtest"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"testing"
	"time"
)

func TestPurchases(t *testing.T) {
	h := modtest.New(t)
	now := time.Date(2026, 1, 1, 15, 59, 59, 0, time.UTC)
	m := New(h.C)
	m.now = func() time.Time { return now }
	cmd := pb.CmdID_CMD_SHOP_BUY_REQ
	q := &pb.ShopBuyReq{GoodsId: 1, Count: 3}
	h.CheckGate(m, cmd, q)
	h.Call(cmd, q, 0)
	h.Call(cmd, q, errcode.ERR_PURCHASE_LIMIT_REACHED)
	q.GoodsId = 2
	q.Count = 1
	h.Call(cmd, q, 0)
	now = now.Add(time.Second)
	h.Call(cmd, q, errcode.ERR_PURCHASE_LIMIT_REACHED)
	list := h.Call(pb.CmdID_CMD_SHOP_LIST_REQ, &pb.ShopListReq{}, 0).(*pb.ShopListResp)
	if list.Goods[0].Purchased != 0 || list.Goods[1].Purchased != 1 {
		t.Fatal(list)
	}
	q.GoodsId = 1
	h.Call(cmd, q, 0)
	q.GoodsId = 3
	q.Count = 0
	h.Call(cmd, q, errcode.ERR_INVALID_ARGUMENT)
	q.Count = 2147483647
	h.Call(cmd, q, errcode.ERR_CURRENCY_NOT_ENOUGH)
	q.Count = 2
	h.Call(cmd, q, 0)
	s := h.State()
	if s.Gold != 7800 || s.Diamond != 2800 || s.Items[201001] != 20 || s.Items[201002] != 2 || len(s.Equips) != 2 || len(h.DB.Audits()) != 12 {
		t.Fatal(s)
	}
}
