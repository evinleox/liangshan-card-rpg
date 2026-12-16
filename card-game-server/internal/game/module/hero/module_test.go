package hero_test

import (
	"context"
	"sync"
	"testing"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func setup(t *testing.T, seed func(*repo.PlayerState, *config.Config)) (*router.Router, *memory.Store, *actor.ActorManager) {
	t.Helper()
	c, err := config.Load("../../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	db := memory.New()
	s := attr.NewPlayer(1, c)
	seed(s, c)
	if err := db.Save(context.Background(), s); err != nil {
		t.Fatal(err)
	}
	actors := actor.NewManager(db, db, c)
	t.Cleanup(func() {
		if err := actors.Shutdown(context.Background()); err != nil {
			t.Error(err)
		}
	})
	r := router.New(router.NewFeatureGate(c.Modules()), actors)
	module.RegisterAll(r, c)
	return r, db, actors
}

func TestConcurrentProgression(t *testing.T) {
	ctx := context.Background()
	for _, tc := range []struct {
		name        string
		cmd         pb.CmdID
		req         proto.Message
		id          int32
		count, gold int64
		failure     errcode.Code
	}{
		{"synthesize", pb.CmdID_CMD_SYNTHESIZE_HERO_REQ, &pb.SynthesizeHeroReq{HeroId: 1003}, 1003, 30, 0, errcode.ERR_HERO_ALREADY_OWNED},
		{"rarity", pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ, &pb.UpgradeHeroRarityReq{HeroId: 1002}, 1002, 60, 10000, errcode.ERR_FRAGMENT_NOT_ENOUGH},
		{"star", pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, &pb.UpgradeHeroStarReq{HeroId: 1002}, 1002, 20, 5000, errcode.ERR_FRAGMENT_NOT_ENOUGH},
	} {
		t.Run(tc.name, func(t *testing.T) {
			frag := 200000 + tc.id
			r, db, actors := setup(t, func(s *repo.PlayerState, c *config.Config) { s.Items[frag] = tc.count; s.Gold = tc.gold })
			start := make(chan struct{})
			results := make(chan errcode.Code, 20)
			var wg sync.WaitGroup
			for i := 0; i < 20; i++ {
				wg.Add(1)
				go func() { defer wg.Done(); <-start; _, code := r.Dispatch(ctx, 1, tc.cmd, tc.req); results <- code }()
			}
			close(start)
			wg.Wait()
			close(results)
			wins := 0
			for code := range results {
				if code == errcode.OK {
					wins++
				} else if code != tc.failure {
					t.Fatal(code)
				}
			}
			if wins != 1 {
				t.Fatal(wins)
			}
			if err := actors.Shutdown(ctx); err != nil {
				t.Fatal(err)
			}
			s, err := db.Load(ctx, 1)
			if err != nil || s.Items[frag] != 0 || s.Gold != 0 || s.Heroes[tc.id] == nil || len(db.Audits()) != 6 {
				t.Fatal(err, s)
			}
		})
	}
}

func TestGrowthAndDefense(t *testing.T) {
	ctx := context.Background()
	r, db, actors := setup(t, func(s *repo.PlayerState, c *config.Config) { s.Items[201002] = 380; s.Gold = 90000 })
	rarity := &pb.UpgradeHeroRarityReq{HeroId: 1002}
	for i, want := range []int64{2937, 3760} {
		v, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ, rarity)
		if code != errcode.OK || v.(*pb.UpgradeHeroRarityResp).Hero.Attr.Hp != want {
			t.Fatal(i, code, v)
		}
	}
	if _, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ, rarity); code != errcode.ERR_HERO_MAX_RARITY {
		t.Fatal(code)
	}
	star := &pb.UpgradeHeroStarReq{HeroId: 1002}
	for i := int32(2); i <= 5; i++ {
		v, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, star)
		if code != errcode.OK || v.(*pb.UpgradeHeroStarResp).Hero.Star != i {
			t.Fatal(code, v)
		}
		v.(*pb.UpgradeHeroStarResp).Hero.Star = 0 // reply must not alias actor state
	}
	if _, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, star); code != errcode.ERR_HERO_MAX_STAR {
		t.Fatal(code)
	}
	snap, err := db.GetSnapshot(ctx, 1)
	if err != nil {
		t.Fatal(err)
	}
	u := snap.Defense.Units[0]
	if u.Attr.Hp != 4963 || u.Rarity != "SSR" || u.Star != 5 || len(u.NormalSkillIds) != 3 {
		t.Fatal(u)
	}
	if err := actors.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	s, err := db.Load(ctx, 1)
	if err != nil || s.Items[201002] != 0 || s.Gold != 0 {
		t.Fatal(s, err)
	}
}

func TestTenSlotsAndWeapon(t *testing.T) {
	ctx := context.Background()
	r, db, _ := setup(t, func(s *repo.PlayerState, c *config.Config) {
		h, _ := c.Hero(1001)
		s.Heroes[1001] = attr.NewHero(h)
		attr.RecalcAttr(s.Heroes[1001], s.Equips, c)
		s.Items[301001] = 30
		for _, id := range []int32{3011, 3012, 3013, 3014, 3015, 3016, 3037, 3038, 3039, 3021} {
			spec, _ := c.Equip(id)
			attr.GrantEquip(s, spec, "test")
		}
	})
	equip := func(id int32, uid int64) errcode.Code {
		_, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_EQUIP_ITEM_REQ, &pb.EquipItemReq{HeroId: id, EquipUid: uid})
		return code
	}
	off := func(slot int32) errcode.Code {
		_, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_UNEQUIP_ITEM_REQ, &pb.UnequipItemReq{HeroId: 1002, Slot: slot})
		return code
	}
	if off(-1) != errcode.ERR_INVALID_SLOT || off(10) != errcode.ERR_INVALID_SLOT || off(9) != errcode.ERR_SLOT_EMPTY {
		t.Fatal("bounds")
	}
	q := &pb.SynthesizeWeaponReq{EquipCfgId: 4001}
	v, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_SYNTHESIZE_WEAPON_REQ, q)
	if code != errcode.OK || v.(*pb.SynthesizeWeaponResp).Remaining.Count != 0 {
		t.Fatal(v)
	}
	uid := v.(*pb.SynthesizeWeaponResp).Equip.EquipUid
	if equip(1002, uid) != errcode.ERR_EQUIP_HERO_MISMATCH || equip(1001, uid) != errcode.OK || equip(1001, 1) != errcode.ERR_EQUIP_HERO_MISMATCH {
		t.Fatal("exclusive")
	}
	if _, code = r.Dispatch(ctx, 1, pb.CmdID_CMD_SYNTHESIZE_WEAPON_REQ, q); code != errcode.ERR_FRAGMENT_NOT_ENOUGH {
		t.Fatal(code)
	}
	snap := func() *pb.UnitSnap {
		v, err := db.GetSnapshot(ctx, 1)
		if err != nil {
			t.Fatal(err)
		}
		return v.Defense.Units[0]
	}
	base := snap()
	for n := 0; n < 3; n++ {
		if equip(1002, 11) != errcode.OK {
			t.Fatal("replacement")
		}
		for i := int64(2); i <= 10; i++ {
			if equip(1001, i) != 0 || equip(1002, i) != 0 || equip(1002, i) != 0 {
				t.Fatal(i)
			}
		}
		if u := snap(); u.Rage != 50 || len(u.StartBuffs) != 1 || u.StartBuffs[0].Value != 1500 {
			t.Fatal(u)
		}
		for i := int32(0); i < 10; i++ {
			if off(i) != 0 {
				t.Fatal(i)
			}
		}
		if equip(1002, 1) != 0 || !proto.Equal(base, snap()) {
			t.Fatal("stat drift")
		}
	}
}

func TestFormation(t *testing.T) {
	r, db, _ := setup(t, func(s *repo.PlayerState, c *config.Config) {
		for id := int32(1001); id <= 1005; id++ {
			if id == 1002 {
				continue
			}
			spec, _ := c.Hero(id)
			h := attr.NewHero(spec)
			attr.RecalcAttr(h, s.Equips, c)
			s.Heroes[id] = h
		}
	})
	f := &pb.Formation{Type: pb.FormationType_FORMATION_PVP_DEF}
	set := func() errcode.Code {
		_, code := r.Dispatch(context.Background(), 1, pb.CmdID_CMD_SET_FORMATION_REQ, &pb.SetFormationReq{Formation: f})
		return code
	}
	if set() != errcode.ERR_INVALID_FORMATION {
		t.Fatal("empty")
	}
	for i := int32(5); i > 0; i-- {
		f.Members = append(f.Members, &pb.Position{Pos: i, HeroId: 1006 - i})
	}
	if set() != errcode.OK {
		t.Fatal("valid team")
	}
	f.Members[0].HeroId = 1002
	if set() != errcode.ERR_DUPLICATE_HERO {
		t.Fatal("duplicate")
	}
	f.Members[0].HeroId = 1010
	if set() != errcode.ERR_HERO_NOT_OWNED {
		t.Fatal("unowned")
	}
	f.Members[0].HeroId = 1001
	f.Members[0].Pos = 4
	if set() != errcode.ERR_INVALID_POSITION {
		t.Fatal("duplicate pos")
	}
	snap, err := db.GetSnapshot(context.Background(), 1)
	if err != nil || len(snap.Defense.Units) != 5 || snap.Defense.Units[4].HeroId != 1001 {
		t.Fatal(snap, err)
	}
}
