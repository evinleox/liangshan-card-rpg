package chat

import (
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
	"strings"
	"testing"
	"time"
)

func TestChatAndArchive(t *testing.T) {
	h := modtest.New(t)
	now := time.Unix(0, 0)
	m := New(h.C, new(memory.Social), func() time.Time { return now }, nil)
	send := pb.CmdID_CMD_CHAT_SEND_REQ
	h.CheckGate(m, send, new(pb.ChatSendReq))
	h.Call(send, &pb.ChatSendReq{Content: strings.Repeat("梁", 121)}, errcode.ERR_INVALID_ARGUMENT)
	h.Call(send, &pb.ChatSendReq{ReplayId: "missing"}, errcode.ERR_REPLAY_NOT_FOUND)
	q := &pb.ChatSendReq{Content: strings.Repeat("梁", 120)}
	h.Call(send, q, 0)
	now = now.Add(1999 * time.Millisecond)
	h.Call(send, q, errcode.ERR_CHAT_COOLDOWN)
	now = now.Add(time.Millisecond)
	h.Call(send, q, 0)
	for i := 0; i < 50; i++ {
		if m.System("公告") != 0 {
			t.Fatal(i)
		}
	}
	hist := h.Call(pb.CmdID_CMD_CHAT_HISTORY_REQ, new(pb.ChatHistoryReq), 0).(*pb.ChatHistoryResp)
	if len(hist.Messages) != 50 || hist.Messages[0].MsgId != 3 || hist.Messages[49].MsgId != 52 {
		t.Fatal(hist)
	}
	hist.Messages[49].Content = "changed"
	if v := h.Call(pb.CmdID_CMD_CHAT_HISTORY_REQ, &pb.ChatHistoryReq{Limit: 1}, 0).(*pb.ChatHistoryResp); v.Messages[0].Content != "公告" {
		t.Fatal(v)
	}
	var ids []string
	for i := 0; i < 201; i++ {
		ids = append(ids, m.archive("演武", &pb.BattleReport{Seed: int64(i)}))
	}
	get := pb.CmdID_CMD_REPLAY_GET_REQ
	h.Call(get, &pb.ReplayGetReq{ReplayId: ids[0]}, errcode.ERR_REPLAY_NOT_FOUND)
	for _, i := range []int{1, 200} {
		v := h.Call(get, &pb.ReplayGetReq{ReplayId: ids[i]}, 0).(*pb.ReplayGetResp)
		if !proto.Equal(v.Report, &pb.BattleReport{Seed: int64(i)}) {
			t.Fatal(v)
		}
	}
	now = now.Add(7 * 24 * time.Hour)
	h.Call(get, &pb.ReplayGetReq{ReplayId: ids[200]}, errcode.ERR_REPLAY_NOT_FOUND)
	h.Gate.SetEnabled("chat", false)
	h.Call(get, new(pb.ReplayGetReq), errcode.ERR_MODULE_DISABLED)
	if m.System("公告") != errcode.ERR_MODULE_DISABLED {
		t.Fatal("disabled chat broadcast")
	}
}
