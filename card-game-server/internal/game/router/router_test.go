package router_test

import (
	"context"
	"sync"
	"testing"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

func TestGate(t *testing.T) {
	c, err := config.Load("../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	db := memory.New()
	actors := actor.NewManager(db, db, c)
	g := router.NewFeatureGate(c.Modules())
	r := router.New(g, actors)
	module.RegisterAll(r, c)
	q := &pb.GachaDrawReq{PoolId: 1, Count: 1}
	g.SetEnabled("gacha", false)
	v, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_GACHA_DRAW_REQ, q)
	if code != errcode.ERR_MODULE_DISABLED || v.(*pb.Error).Code != code {
		t.Fatal(v, code)
	}
	if _, err := db.GetSnapshot(ctx, 1); err != repo.ErrNotFound {
		t.Fatal("disabled request reached actor")
	}
	if _, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_HERO_LIST_REQ, &pb.HeroListReq{}); code != errcode.OK {
		t.Fatal(code)
	}
	g.SetEnabled("gacha", true)
	v, code = r.Dispatch(ctx, 1, pb.CmdID_CMD_GACHA_DRAW_REQ, q)
	if code != errcode.OK || v.(*pb.GachaDrawResp).Balance != 2700 {
		t.Fatal(v, code)
	}
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < 100; j++ {
				g.SetEnabled("gacha", j%2 == 0)
				g.IsEnabled("gacha")
			}
		}()
	}
	wg.Wait()
	if err := actors.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	logs := db.Audits()
	if len(logs) != 7 {
		t.Fatal(logs)
	}
	cost := logs[4]
	if cost.UID != 1 || cost.Reason != "gacha:1" || cost.Delta != -300 || cost.After != 2700 || cost.TS == 0 {
		t.Fatal(cost)
	}
}
