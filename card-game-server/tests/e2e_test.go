package tests

import (
	"context"
	"encoding/json"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"card-game-server/internal/allinone"
	"card-game-server/internal/login"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/codec"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"golang.org/x/net/websocket"
	"google.golang.org/protobuf/proto"
)

func must(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}
func replaceTable(t *testing.T, dir, file, old, new string) {
	t.Helper()
	path := filepath.Join(dir, file+".json")
	b, err := os.ReadFile(path)
	must(t, err)
	if !strings.Contains(string(b), old) {
		t.Fatal("fixture changed", file, old)
	}
	must(t, os.WriteFile(path, []byte(strings.Replace(string(b), old, new, 1)), 0600))
}

// Only the test directory is edited. The deterministic pool and initial gold
// make the progression chain reproducible without granting anything via the DB.
func e2eTables(t *testing.T) string {
	dir := t.TempDir()
	paths, err := filepath.Glob("../configs/*.json")
	must(t, err)
	for _, p := range paths {
		data, err := os.ReadFile(p)
		must(t, err)
		if filepath.Base(p) == "gacha.json" {
			var pools []config.Pool
			must(t, json.Unmarshal(data, &pools))
			pools[0].Drops = []config.Drop{{FragmentID: 201003, Count: 30, Weight: 1, PityTarget: true}}
			data, err = json.Marshal(pools)
			must(t, err)
		}
		must(t, os.WriteFile(filepath.Join(dir, filepath.Base(p)), data, 0600))
	}
	replaceTable(t, dir, "growth", `"gold": 10000`, `"gold": 20000`)
	return dir
}

func post(t *testing.T, url, body, token string, status int) login.Response {
	t.Helper()
	q, err := http.NewRequest(http.MethodPost, url, strings.NewReader(body))
	must(t, err)
	q.Header.Set("Content-Type", "application/json")
	if token != "" {
		q.Header.Set("Authorization", "Bearer "+token)
	}
	r, err := (&http.Client{Timeout: 15 * time.Second}).Do(q)
	must(t, err)
	defer r.Body.Close()
	var v login.Response
	must(t, json.NewDecoder(r.Body).Decode(&v))
	if r.StatusCode != status || status == 200 && v.Code != 0 || status != 200 && v.Code == 0 {
		t.Fatalf("%s: status=%d code=%s", url, r.StatusCode, v.Code)
	}
	return v
}

type peer struct {
	net.Conn
	t   *testing.T
	seq uint32
}

func connect(t *testing.T, l login.Response, ws bool) *peer {
	t.Helper()
	var c net.Conn
	if ws {
		w, err := websocket.Dial(l.WS, "", "http://localhost")
		must(t, err)
		w.PayloadType = websocket.BinaryFrame
		c = w
	} else {
		v, err := net.DialTimeout("tcp", l.TCP, 5*time.Second)
		must(t, err)
		c = v
	}
	t.Cleanup(func() { _ = c.Close() })
	return &peer{c, t, 123}
}
func (p *peer) receive(cmd pb.CmdID, seq uint32, out proto.Message) {
	p.t.Helper()
	must(p.t, p.SetReadDeadline(time.Now().Add(10*time.Second)))
	v, err := codec.Decode(p.Conn)
	must(p.t, err)
	for v.Seq == 0 && v.CmdID != uint16(cmd) && (v.CmdID == uint16(pb.CmdID_CMD_MAIL_NOTIFY) || v.CmdID == uint16(pb.CmdID_CMD_CHAT_NOTIFY)) {
		v, err = codec.Decode(p.Conn)
		must(p.t, err)
	}
	if v.CmdID != uint16(cmd) || v.Seq != seq {
		p.t.Fatalf("frame got %d/%d want %d/%d", v.CmdID, v.Seq, cmd, seq)
	}
	must(p.t, proto.Unmarshal(v.Payload, out))
}
func (p *peer) call(cmd pb.CmdID, in, out proto.Message, want errcode.Code) {
	p.t.Helper()
	p.seq++
	b, err := proto.Marshal(in)
	must(p.t, err)
	packet, err := codec.Encode(codec.Packet{CmdID: uint16(cmd), Seq: p.seq, Payload: b})
	must(p.t, err)
	must(p.t, p.SetWriteDeadline(time.Now().Add(5*time.Second)))
	_, err = p.Write(packet)
	must(p.t, err)
	p.receive(cmd+1, p.seq, out)
	if got := out.(interface{ GetCode() pb.ErrorCode }).GetCode(); got != want {
		p.t.Fatalf("%s got %s want %s", cmd, got, want)
	}
}
func (p *peer) auth(l login.Response, want errcode.Code) {
	p.t.Helper()
	p.call(pb.CmdID_CMD_AUTH_REQ, &pb.AuthReq{Uid: l.UID, Token: l.Token}, new(pb.AuthResp), want)
}
func (p *peer) kick(reason pb.KickReason) {
	p.t.Helper()
	v := new(pb.KickNotify)
	p.receive(pb.CmdID_CMD_KICK_NOTIFY, 0, v)
	if v.Reason != reason {
		p.t.Fatal(v)
	}
}

func TestAllInOne(t *testing.T) {
	dir := e2eTables(t)
	key := t.Name()
	srv, err := allinone.Start(allinone.Options{ConfigDir: dir, AdminToken: key})
	must(t, err)
	t.Cleanup(func() { must(t, srv.Shutdown(context.Background())) })
	journey(t, dir, key, cluster{srv.HTTPAddr, srv.TCPAddr, srv.WSAddr, srv.DB, srv.Shutdown})
}

type cluster struct {
	HTTPAddr, TCPAddr, WSAddr string
	DB                        *memory.Store
	Shutdown                  func(context.Context) error
}

func journey(t *testing.T, dir, key string, srv cluster) {
	loginURL := srv.HTTPAddr + "/api/v1/login"
	body := `{"account":"journey","password":"fixture"}`
	l := post(t, loginURL, body, "", 200)
	if l.UID == 0 || l.Token == "" || l.TCP != srv.TCPAddr || l.WS != srv.WSAddr {
		t.Fatal("invalid login response")
	}
	unauth := connect(t, l, false)
	raw, err := codec.Encode(codec.Packet{CmdID: uint16(pb.CmdID_CMD_PLAYER_INFO_REQ), Seq: 88})
	must(t, err)
	_, err = unauth.Write(raw)
	must(t, err)
	denied := new(pb.AuthResp)
	unauth.receive(pb.CmdID_CMD_AUTH_RESP, 88, denied)
	if denied.Code != errcode.ERR_AUTH_REQUIRED {
		t.Fatal(denied)
	}
	tcp := connect(t, l, false)
	tcp.auth(l, 0)
	welcome := new(pb.MailNotify)
	tcp.receive(pb.CmdID_CMD_MAIL_NOTIFY, 0, welcome)
	if welcome.UnreadCount != 1 || welcome.Latest.GetTitle() != "梁山聚义迎新礼" {
		t.Fatal(welcome)
	}
	tcp.call(pb.CmdID_CMD_HEARTBEAT_REQ, new(pb.HeartbeatReq), new(pb.HeartbeatResp), 0)
	replay := connect(t, l, true)
	replay.auth(l, errcode.ERR_TOKEN_INVALID)
	draw := new(pb.GachaDrawResp)
	tcp.call(pb.CmdID_CMD_GACHA_DRAW_REQ, &pb.GachaDrawReq{PoolId: 1, Count: 10}, draw, 0)
	if len(draw.Drops) != 10 || draw.Balance != 300 {
		t.Fatal(draw)
	}
	tcp.call(pb.CmdID_CMD_SYNTHESIZE_HERO_REQ, &pb.SynthesizeHeroReq{HeroId: 1003}, new(pb.SynthesizeHeroResp), 0)
	tcp.call(pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ, &pb.UpgradeHeroRarityReq{HeroId: 1003}, new(pb.UpgradeHeroRarityResp), 0)
	star := new(pb.UpgradeHeroStarResp)
	tcp.call(pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, &pb.UpgradeHeroStarReq{HeroId: 1003}, star, 0)
	if star.Hero.Star != 2 || star.Hero.Rarity != "SR" || star.Gold != 5000 {
		t.Fatal(star)
	}
	off := new(pb.UnequipItemResp)
	tcp.call(pb.CmdID_CMD_UNEQUIP_ITEM_REQ, &pb.UnequipItemReq{HeroId: 1002, Slot: 0}, off, 0)
	tcp.call(pb.CmdID_CMD_EQUIP_ITEM_REQ, &pb.EquipItemReq{HeroId: 1002, EquipUid: off.Equip.EquipUid}, new(pb.EquipItemResp), 0)
	f := &pb.Formation{Type: pb.FormationType_FORMATION_PVE, Members: []*pb.Position{{Pos: 1, HeroId: 1002}}}
	tcp.call(pb.CmdID_CMD_SET_FORMATION_REQ, &pb.SetFormationReq{Formation: f}, new(pb.SetFormationResp), 0)
	next := post(t, loginURL, body, "", 200)
	if next.UID != l.UID || next.Token == l.Token {
		t.Fatal("relogin")
	}
	ws := connect(t, next, true)
	ws.auth(next, 0)
	tcp.kick(pb.KickReason_REASON_DUPLICATE_LOGIN)
	ws.call(pb.CmdID_CMD_HEARTBEAT_REQ, new(pb.HeartbeatReq), new(pb.HeartbeatResp), 0)
	ws.call(pb.CmdID_CMD_SHOP_BUY_REQ, &pb.ShopBuyReq{GoodsId: 3, Count: 1}, new(pb.ShopBuyResp), 0)
	ws.call(pb.CmdID_CMD_MONTHLY_CARD_ACTIVATE_REQ, &pb.MonthlyCardActivateReq{CardId: 1}, new(pb.MonthlyCardActivateResp), 0)
	ws.call(pb.CmdID_CMD_MONTHLY_CARD_CLAIM_REQ, &pb.MonthlyCardClaimReq{CardId: 1}, new(pb.MonthlyCardClaimResp), 0)
	var stage *pb.PveChallengeResp
	for id := int32(1); id <= 5; id++ {
		v := new(pb.PveChallengeResp)
		ws.call(pb.CmdID_CMD_PVE_CHALLENGE_REQ, &pb.PveChallengeReq{StageId: id}, v, 0)
		stage = v
		if v.ReplayId == "" {
			t.Fatal("missing campaign replay")
		}
		if !v.Report.AttackerWon || v.MaxStageId != id+1 {
			t.Fatal("stage failed", id)
		}
	}
	ws.call(pb.CmdID_CMD_BATTLE_PASS_CLAIM_REQ, &pb.BattlePassClaimReq{Level: 1}, new(pb.BattlePassClaimResp), 0)
	list := new(pb.ArenaListOpponentsResp)
	ws.call(pb.CmdID_CMD_ARENA_LIST_OPPONENTS_REQ, new(pb.ArenaListOpponentsReq), list, 0)
	arenaResult := new(pb.ArenaChallengeResp)
	ws.call(pb.CmdID_CMD_ARENA_CHALLENGE_REQ, &pb.ArenaChallengeReq{TargetUid: list.Opponents[0].Uid}, arenaResult, 0)
	boss := new(pb.CrossBossChallengeResp)
	ws.call(pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ, new(pb.CrossBossChallengeReq), boss, 0)
	if boss.WeeklyDamage <= 0 || boss.Remaining != 2 {
		t.Fatal("cross score")
	}
	wallet := func() *pb.PlayerInfoResp {
		info := new(pb.PlayerInfoResp)
		ws.call(pb.CmdID_CMD_PLAYER_INFO_REQ, new(pb.PlayerInfoReq), info, 0)
		return info
	}
	funds := wallet()
	if len(arenaResult.Rewards) != 1 || arenaResult.Rewards[0].Kind != "arena_coin" || funds.ArenaCoin != arenaResult.Rewards[0].Count || funds.BossCoin < 80 {
		t.Fatal("missing wallet rewards", funds)
	}
	goods := new(pb.ShopListResp)
	ws.call(pb.CmdID_CMD_SHOP_LIST_REQ, &pb.ShopListReq{Tab: "crossboss"}, goods, 0)
	if len(goods.Goods) != 5 || goods.Goods[0].Tab != "crossboss" || goods.Goods[0].Currency != "boss_coin" {
		t.Fatal(goods)
	}
	buy := new(pb.ShopBuyResp)
	ws.call(pb.CmdID_CMD_SHOP_BUY_REQ, &pb.ShopBuyReq{GoodsId: 201, Count: 1}, buy, 0)
	if after := wallet(); after.BossCoin != funds.BossCoin-80 || buy.Balance != after.BossCoin || after.Gold != funds.Gold || after.Diamond != funds.Diamond || after.ArenaCoin != funds.ArenaCoin {
		t.Fatal("wallet mismatch", after)
	}
	towerResult := towerJourney(t, srv, key, ws)
	socialJourney(t, srv, key, l.UID, ws, stage, arenaResult, boss, towerResult)
	toggle := srv.HTTPAddr + "/admin/module/toggle"
	disable := `{"module":"shop","enabled":false}`
	post(t, toggle, disable, "", 403)
	post(t, toggle, disable, key, 200)
	shop := func(want errcode.Code) *pb.ShopListResp {
		v := new(pb.ShopListResp)
		ws.call(pb.CmdID_CMD_SHOP_LIST_REQ, new(pb.ShopListReq), v, want)
		return v
	}
	shop(errcode.ERR_MODULE_DISABLED)
	attack := func() int64 {
		v := new(pb.HeroListResp)
		ws.call(pb.CmdID_CMD_HERO_LIST_REQ, new(pb.HeroListReq), v, 0)
		for _, h := range v.Heroes {
			if h.HeroId == 1002 {
				return h.Attr.Atk
			}
		}
		t.Fatal("missing starter")
		return 0
	}
	before := attack()
	reload := srv.HTTPAddr + "/admin/config/reload"
	replaceTable(t, dir, "heroes", `"atk": 225`, `"atk": 425`)
	replaceTable(t, dir, "shop", `"price": 500`, `"price": 333`)
	replaceTable(t, dir, "modules", `"gacha": true`, `"gacha": false`)
	replaceTable(t, dir, "cross_boss", `"daily_limit": 3`, `"daily_limit": 4`)
	post(t, reload, "{}", key, 200)
	if srv.DB != nil {
		defense, err := srv.DB.GetSnapshot(context.Background(), l.UID)
		must(t, err)
		if len(defense.Defense.Units) == 0 || defense.Defense.Units[0].Attr.Atk != (before+220)*112/100 {
			t.Fatalf("stale defense before owner request: %v", defense)
		}
	}
	ws.call(pb.CmdID_CMD_GACHA_DRAW_REQ, &pb.GachaDrawReq{PoolId: 1, Count: 1}, new(pb.GachaDrawResp), errcode.ERR_MODULE_DISABLED)
	if got := attack(); got != before+220 {
		t.Fatalf("ATK %d -> %d", before, got)
	}
	savedReplay := new(pb.ReplayGetResp)
	ws.call(pb.CmdID_CMD_REPLAY_GET_REQ, &pb.ReplayGetReq{ReplayId: boss.ReplayId}, savedReplay, 0)
	if !proto.Equal(savedReplay.Report, boss.Report) {
		t.Fatal("hot reload changed archived report")
	}
	info := new(pb.CrossBossInfoResp)
	ws.call(pb.CmdID_CMD_CROSS_BOSS_INFO_REQ, new(pb.CrossBossInfoReq), info, 0)
	if info.Remaining != 3 || info.WeeklyDamage != boss.WeeklyDamage {
		t.Fatal(info)
	}
	shop(errcode.ERR_MODULE_DISABLED)
	post(t, toggle, `{"module":"shop","enabled":true}`, key, 200)
	if shop(0).Goods[0].Price != 333 {
		t.Fatal("stale shop")
	}
	replaceTable(t, dir, "heroes", `"atk": 425`, `"atk": 0`)
	replaceTable(t, dir, "shop", `"price": 333`, `"price": 555`)
	replaceTable(t, dir, "modules", `"gacha": false`, `"gacha": true`)
	post(t, reload, "{}", key, 400)
	ws.call(pb.CmdID_CMD_GACHA_DRAW_REQ, &pb.GachaDrawReq{PoolId: 1, Count: 1}, new(pb.GachaDrawResp), errcode.ERR_MODULE_DISABLED)
	if attack() != before+220 || shop(0).Goods[0].Price != 333 {
		t.Fatal("partial reload")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	must(t, srv.Shutdown(ctx))
	ws.kick(pb.KickReason_REASON_SHUTDOWN)
	if srv.DB == nil {
		return
	}
	saved, err := srv.DB.Load(ctx, l.UID)
	must(t, err)
	if saved.MaxStageID != 6 || saved.Heroes[1003].Star != 2 || saved.Heroes[1002].Attr.Atk != before+220 {
		t.Fatal("missing shutdown flush")
	}
}

func TestGateTimeout(t *testing.T) {
	srv, err := allinone.Start(allinone.Options{ConfigDir: "../configs", HeartbeatTimeout: 500 * time.Millisecond})
	must(t, err)
	defer srv.Shutdown(context.Background())
	l := post(t, srv.HTTPAddr+"/api/v1/login", `{"guest":true}`, "", 200)
	p := connect(t, l, false)
	p.auth(l, 0)
	p.kick(pb.KickReason_REASON_HEARTBEAT_TIMEOUT)
}
