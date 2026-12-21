package mail

import (
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"context"
	"math"
	"testing"
	"time"
)

func TestDeliveryAndExpiry(t *testing.T) {
	h := modtest.New(t)
	now := time.Unix(1700000000, 0)
	db := new(memory.Social)
	m := New(h.C, db, func() time.Time { return now }, nil)
	list := pb.CmdID_CMD_MAIL_LIST_REQ
	h.CheckGate(m, list, new(pb.MailListReq))
	ctx := context.Background()
	send := func(uid int64) int64 {
		id, code := m.Send(ctx, SendRequest{TargetUID: uid, Title: "贺礼", Attachments: []config.Reward{{Kind: "gold", Count: 30}}})
		if code != 0 {
			t.Fatal(code)
		}
		return id
	}
	one, all := send(1), send(0)
	send(2)
	if _, code := m.Send(ctx, SendRequest{Title: "错误", Attachments: []config.Reward{{Kind: "gold", Count: -1}}}); code != errcode.ERR_INVALID_ARGUMENT {
		t.Fatal(code)
	}
	box := func(uid int64) *pb.MailListResp {
		msg, code := h.R.Dispatch(ctx, uid, list, new(pb.MailListReq))
		if code != 0 {
			t.Fatal(code)
		}
		return msg.(*pb.MailListResp)
	}
	if b := box(1); b.UnreadCount != 3 || len(b.Mails) != 3 {
		t.Fatal(b)
	}
	if b := box(3); b.UnreadCount != 2 || b.Mails[0].MailId != all {
		t.Fatal(b)
	}
	del, claim := pb.CmdID_CMD_MAIL_DELETE_REQ, pb.CmdID_CMD_MAIL_CLAIM_REQ
	h.Call(del, &pb.MailDeleteReq{MailId: one}, errcode.ERR_MAIL_UNCLAIMED)
	h.Call(claim, &pb.MailClaimReq{MailId: one}, 0)
	h.Call(claim, &pb.MailClaimReq{MailId: one}, errcode.ERR_ALREADY_CLAIMED)
	if d := h.Call(del, new(pb.MailDeleteReq), 0).(*pb.MailDeleteResp); len(d.DeletedIds) != 1 || d.DeletedIds[0] != one {
		t.Fatal(d)
	}
	if v := h.Call(claim, new(pb.MailClaimReq), 0).(*pb.MailClaimResp); len(v.ClaimedIds) != 2 {
		t.Fatal(v)
	}
	if v := h.Call(claim, new(pb.MailClaimReq), 0).(*pb.MailClaimResp); len(v.ClaimedIds) != 0 {
		t.Fatal(v)
	}
	if s := h.State(); s.Gold != 15060 || s.Diamond != 3300 || box(1).UnreadCount != 0 {
		t.Fatal(s.Gold)
	}
	h.Call(del, new(pb.MailDeleteReq), 0)
	if len(box(1).Mails) != 0 || box(3).UnreadCount != 2 {
		t.Fatal("shared read state")
	}
	now = now.Add(7 * 24 * time.Hour)
	if b := box(3); len(b.Mails) != 0 {
		t.Fatal(b)
	}
	h.Call(claim, &pb.MailClaimReq{MailId: all}, errcode.ERR_MAIL_NOT_FOUND)
	h.Gate.SetEnabled("mail", false)
	if _, code := m.Send(ctx, SendRequest{Title: "关闭"}); code != errcode.ERR_MODULE_DISABLED {
		t.Fatal(code)
	}
}
func TestClaimAllRollback(t *testing.T) {
	h := modtest.New(t)
	m := New(h.C, new(memory.Social), time.Now, nil)
	h.CheckGate(m, pb.CmdID_CMD_MAIL_LIST_REQ, new(pb.MailListReq))
	s := attr.NewPlayer(2, h.C)
	s.Gold = math.MaxInt64
	ctx := context.Background()
	if err := h.DB.Save(ctx, s); err != nil {
		t.Fatal(err)
	}
	if _, code := m.Send(ctx, SendRequest{Title: "测试", Attachments: []config.Reward{{Kind: "diamond", Count: 100}}}); code != 0 {
		t.Fatal(code)
	}
	if _, code := h.R.Dispatch(ctx, 2, pb.CmdID_CMD_MAIL_CLAIM_REQ, new(pb.MailClaimReq)); code != errcode.ERR_INTERNAL {
		t.Fatal(code)
	}
	v, code := h.R.Dispatch(ctx, 2, pb.CmdID_CMD_MAIL_LIST_REQ, new(pb.MailListReq))
	if code != 0 || v.(*pb.MailListResp).UnreadCount != 2 {
		t.Fatal(code, v)
	}
}
