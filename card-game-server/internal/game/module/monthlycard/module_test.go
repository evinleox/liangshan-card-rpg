package monthlycard

import (
	"card-game-server/internal/game/modtest"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"testing"
	"time"
)

func TestRenewAndClaim(t *testing.T) {
	h := modtest.New(t)
	now := time.Date(2026, 1, 1, 15, 59, 59, 0, time.UTC)
	m := New(h.C)
	m.now = func() time.Time { return now }
	cmd := pb.CmdID_CMD_MONTHLY_CARD_CLAIM_REQ
	q := &pb.MonthlyCardClaimReq{CardId: 1}
	h.CheckGate(m, cmd, q)
	h.Call(cmd, q, errcode.ERR_CARD_INACTIVE)
	activate := func() *pb.MonthlyCardActivateResp {
		return h.Call(pb.CmdID_CMD_MONTHLY_CARD_ACTIVATE_REQ, &pb.MonthlyCardActivateReq{CardId: 1}, 0).(*pb.MonthlyCardActivateResp)
	}
	activate()
	h.Call(cmd, q, 0)
	v := activate()
	if v.Card.ExpireAt != now.Unix()+60*86400 || !v.Card.ClaimedToday {
		t.Fatal(v)
	}
	h.Call(cmd, q, errcode.ERR_ALREADY_CLAIMED)
	now = now.Add(time.Second)
	h.Call(cmd, q, 0)
	info := h.Call(pb.CmdID_CMD_MONTHLY_CARD_INFO_REQ, &pb.MonthlyCardInfoReq{}, 0).(*pb.MonthlyCardInfoResp)
	if !info.Cards[0].ClaimedToday || h.State().Diamond != 3800 {
		t.Fatal(info)
	}
	now = time.Unix(v.Card.ExpireAt, 0)
	h.Call(cmd, q, errcode.ERR_CARD_INACTIVE)
}
