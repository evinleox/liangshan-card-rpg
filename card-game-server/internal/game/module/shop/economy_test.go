package shop

import (
	"context"
	"testing"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/game/reward"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

func TestTabs(t *testing.T) {
	h := modtest.New(t)
	cmd := pb.CmdID_CMD_SHOP_LIST_REQ
	h.CheckGate(New(h.C), cmd, &pb.ShopListReq{})
	for tab, count := range map[string]int{"": 14, "general": 4, "arena": 5, "crossboss": 5} {
		list := h.Call(cmd, &pb.ShopListReq{Tab: tab}, 0).(*pb.ShopListResp)
		if len(list.Goods) != count {
			t.Fatal(tab, list)
		}
		for _, g := range list.Goods {
			if g.Name == "" || g.Tab == "" || tab != "" && g.Tab != tab {
				t.Fatal(g)
			}
		}
	}
	h.Call(cmd, &pb.ShopListReq{Tab: "bad"}, errcode.ERR_INVALID_ARGUMENT)
}

func TestFourCurrencyPurchases(t *testing.T) {
	for _, tc := range []struct {
		kind string
		id   int32
		cost int64
	}{{"gold", 1, 500}, {"diamond", 2, 200}, {"arena_coin", 101, 100}, {"boss_coin", 201, 80}} {
		t.Run(tc.kind, func(t *testing.T) {
			h := modtest.New(t)
			cmd := pb.CmdID_CMD_SHOP_BUY_REQ
			q := &pb.ShopBuyReq{GoodsId: tc.id, Count: 1}
			h.CheckGate(New(h.C), cmd, q)
			initial := attr.NewPlayer(1, h.C)
			initial.Gold, initial.Diamond, initial.ArenaCoin, initial.BossCoin = 9000, 9000, 9000, 9000
			initial.Pending = nil
			*reward.Balance(initial, tc.kind) = tc.cost - 1
			if err := h.DB.Save(context.Background(), initial); err != nil {
				t.Fatal(err)
			}
			h.Call(cmd, q, errcode.ERR_CURRENCY_NOT_ENOUGH)
			if got := h.State(); len(got.Purchases) != 0 || len(got.Items) != 0 || len(got.Equips) != 1 || len(h.DB.Audits()) != 0 || *reward.Balance(got, tc.kind) != tc.cost-1 {
				t.Fatal("rejected purchase changed assets", got)
			}
		})
		t.Run(tc.kind+"_exact", func(t *testing.T) {
			h := modtest.New(t)
			cmd := pb.CmdID_CMD_SHOP_BUY_REQ
			q := &pb.ShopBuyReq{GoodsId: tc.id, Count: 1}
			h.CheckGate(New(h.C), cmd, q)
			initial := attr.NewPlayer(1, h.C)
			initial.Pending = nil
			initial.Gold, initial.Diamond, initial.ArenaCoin, initial.BossCoin = 9000, 9000, 9000, 9000
			*reward.Balance(initial, tc.kind) = tc.cost
			if err := h.DB.Save(context.Background(), initial); err != nil {
				t.Fatal(err)
			}
			v := h.Call(cmd, q, 0).(*pb.ShopBuyResp)
			got := h.State()
			if v.Balance != 0 || v.Purchased != 1 || len(v.Rewards) != 1 || got.Purchases[tc.id].Count != 1 {
				t.Fatal(v)
			}
			for _, kind := range []string{"gold", "diamond", "arena_coin", "boss_coin"} {
				want := int64(9000)
				if kind == tc.kind {
					want = 0
				}
				if *reward.Balance(got, kind) != want {
					t.Fatal("wrong wallet", kind)
				}
			}
			logs := h.DB.Audits()
			if len(logs) != 2 || logs[0].Asset != tc.kind || logs[0].Delta != -tc.cost || logs[0].After != 0 || logs[1].Delta <= 0 {
				t.Fatal(logs)
			}
		})
	}
}
