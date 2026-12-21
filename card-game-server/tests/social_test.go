package tests

import (
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"fmt"
	"google.golang.org/protobuf/proto"
	"strings"
	"testing"
)

func socialJourney(t *testing.T, srv cluster, key string, uid int64, ws *peer, stage *pb.PveChallengeResp, arena *pb.ArenaChallengeResp, boss *pb.CrossBossChallengeResp, tower *pb.TowerChallengeResp) {
	quests := new(pb.QuestListResp)
	ws.call(pb.CmdID_CMD_QUEST_LIST_REQ, new(pb.QuestListReq), quests, 0)
	if len(quests.Quests) != 6 {
		t.Fatal(quests)
	}
	for _, v := range quests.Quests {
		if v.Progress != v.Target {
			t.Fatal(v)
		}
		ws.call(pb.CmdID_CMD_QUEST_CLAIM_REQ, &pb.QuestClaimReq{QuestId: v.QuestId}, new(pb.QuestClaimResp), 0)
	}
	for _, n := range []int32{20, 50, 80, 100} {
		chest := new(pb.QuestChestClaimResp)
		ws.call(pb.CmdID_CMD_QUEST_CHEST_CLAIM_REQ, &pb.QuestChestClaimReq{Threshold: n}, chest, 0)
		if len(chest.Rewards) != 3 || chest.Rewards[2].Kind != "pass_exp" {
			t.Fatal(chest)
		}
	}
	history := new(pb.ChatHistoryResp)
	ws.call(pb.CmdID_CMD_CHAT_HISTORY_REQ, new(pb.ChatHistoryReq), history, 0)
	var pity, first bool
	for _, v := range history.Messages {
		if v.Channel != "system" {
			t.Fatal(v)
		}
		pity = pity || strings.Contains(v.Content, "保底")
		first = first || strings.Contains(v.Content, "第一")
	}
	if !pity || arena.Rank == 1 && arena.Report.AttackerWon && !first {
		t.Fatal(history)
	}
	other := post(t, srv.HTTPAddr+"/api/v1/login", `{"guest":true}`, "", 200)
	tcp := connect(t, other, false)
	tcp.auth(other, 0)
	tcp.receive(pb.CmdID_CMD_MAIL_NOTIFY, 0, new(pb.MailNotify))
	for _, v := range []struct {
		id     string
		report *pb.BattleReport
	}{{stage.ReplayId, stage.Report}, {arena.ReplayId, arena.Report}, {boss.ReplayId, boss.Report}, {tower.ReplayId, tower.Report}} {
		replay := new(pb.ReplayGetResp)
		tcp.call(pb.CmdID_CMD_REPLAY_GET_REQ, &pb.ReplayGetReq{ReplayId: v.id}, replay, 0)
		if v.id == "" || replay.ReplayId != v.id || replay.Summary == "" || !proto.Equal(replay.Report, v.report) {
			t.Fatal("archived report mismatch", v.id)
		}
	}
	msg := new(pb.ChatSendResp)
	ws.call(pb.CmdID_CMD_CHAT_SEND_REQ, &pb.ChatSendReq{Content: "并肩作战", ReplayId: tower.ReplayId}, msg, 0)
	notify := new(pb.ChatNotify)
	tcp.receive(pb.CmdID_CMD_CHAT_NOTIFY, 0, notify)
	if !proto.Equal(msg.Message, notify.Message) || notify.Message.SenderUid != uid || notify.Message.Channel != "world" || notify.Message.ReplayId != tower.ReplayId || notify.Message.ReplaySummary == "" {
		t.Fatal(notify)
	}
	url := srv.HTTPAddr + "/admin/"
	post(t, url+"broadcast", `{"content":"公告"}`, "", 403)
	post(t, url+"broadcast", `{"content":"公告"}`, key, 200)
	for _, p := range []*peer{tcp, ws} {
		p.receive(pb.CmdID_CMD_CHAT_NOTIFY, 0, notify)
		if notify.Message.Channel != "system" || notify.Message.Content != "公告" {
			t.Fatal(notify)
		}
	}
	one := fmt.Sprintf(`{"target_uid":%d,"title":"定向","content":"信件","attachments":[{"kind":"gold","count":12}]}`, uid)
	post(t, url+"mail/send", one, "", 403)
	post(t, url+"mail/send", `{"title":"缺少目标"}`, key, 400)
	post(t, url+"mail/send", `{"target_uid":null,"title":"无效目标"}`, key, 400)
	post(t, url+"mail/send", one, key, 200)
	mail := new(pb.MailNotify)
	ws.receive(pb.CmdID_CMD_MAIL_NOTIFY, 0, mail)
	if mail.UnreadCount != 2 || mail.Latest.Title != "定向" {
		t.Fatal(mail)
	}
	post(t, url+"mail/send", `{"target_uid":0,"title":"全服","content":"信件","attachments":[{"kind":"diamond","count":1}]}`, key, 200)
	for _, p := range []*peer{tcp, ws} {
		p.receive(pb.CmdID_CMD_MAIL_NOTIFY, 0, mail)
		if mail.Latest.Title != "全服" {
			t.Fatal(mail)
		}
		count := int32(2)
		if p == ws {
			count = 3
		}
		if mail.UnreadCount != count {
			t.Fatal(mail)
		}
		claimed := new(pb.MailClaimResp)
		p.call(pb.CmdID_CMD_MAIL_CLAIM_REQ, new(pb.MailClaimReq), claimed, 0)
		if len(claimed.ClaimedIds) != int(count) {
			t.Fatal(claimed)
		}
		deleted := new(pb.MailDeleteResp)
		p.call(pb.CmdID_CMD_MAIL_DELETE_REQ, new(pb.MailDeleteReq), deleted, 0)
		if len(deleted.DeletedIds) != int(count) {
			t.Fatal(deleted)
		}
	}
	post(t, url+"module/toggle", `{"module":"chat","enabled":false}`, key, 200)
	ws.call(pb.CmdID_CMD_REPLAY_GET_REQ, &pb.ReplayGetReq{ReplayId: boss.ReplayId}, new(pb.ReplayGetResp), errcode.ERR_MODULE_DISABLED)
	post(t, url+"broadcast", `{"content":"停用"}`, key, 400)
	post(t, url+"module/toggle", `{"module":"chat","enabled":true}`, key, 200)
	tcp.Close()
}
