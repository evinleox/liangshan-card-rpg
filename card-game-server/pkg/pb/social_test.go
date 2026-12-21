package pb_test

import (
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/reflect/protoreflect"
	"strings"
	"testing"
)

func TestSocialContract(t *testing.T) {
	for start, list := range map[int]string{
		8001: "QUEST_LIST_REQ QUEST_LIST_RESP QUEST_CLAIM_REQ QUEST_CLAIM_RESP QUEST_CHEST_CLAIM_REQ QUEST_CHEST_CLAIM_RESP",
		8101: "MAIL_LIST_REQ MAIL_LIST_RESP MAIL_CLAIM_REQ MAIL_CLAIM_RESP MAIL_DELETE_REQ MAIL_DELETE_RESP MAIL_NOTIFY",
		9001: "CHAT_HISTORY_REQ CHAT_HISTORY_RESP CHAT_SEND_REQ CHAT_SEND_RESP CHAT_NOTIFY",
		9013: "REPLAY_GET_REQ REPLAY_GET_RESP",
	} {
		for i, name := range strings.Fields(list) {
			if pb.CmdID_value["CMD_"+name] != int32(start+i) {
				t.Fatal(name)
			}
		}
	}
	msgs := pb.File_client_proto.Messages()
	for name, fields := range map[string]string{
		"QuestProgress": "quest_id progress target claimed",
		"QuestListResp": "code day_key activity quests claimed_chests",
		"QuestClaimReq": "quest_id", "QuestClaimResp": "code activity rewards",
		"QuestChestClaimReq": "threshold", "QuestChestClaimResp": "code rewards",
		"MailItem":     "mail_id title content sender created_at expire_at read claimed attachments",
		"MailListResp": "code mails unread_count", "MailClaimReq": "mail_id", "MailClaimResp": "code claimed_ids rewards",
		"MailDeleteReq": "mail_id", "MailDeleteResp": "code deleted_ids", "MailNotify": "unread_count latest",
		"ChatHistoryReq": "limit", "ChatHistoryResp": "code messages", "ChatSendReq": "content replay_id",
		"ChatSendResp": "code message", "ChatNotify": "message",
		"ChatMessage":  "msg_id channel sender_uid sender_name sender_avatar sender_title_id content replay_id replay_summary sent_at",
		"ReplayGetReq": "replay_id", "ReplayGetResp": "code replay_id summary report",
	} {
		d := msgs.ByName(protoreflect.Name(name))
		for i, f := range strings.Fields(fields) {
			if d == nil || d.Fields().ByNumber(protoreflect.FieldNumber(i+1)) == nil || string(d.Fields().ByNumber(protoreflect.FieldNumber(i+1)).Name()) != f {
				t.Fatal(name, f)
			}
		}
	}
	for _, name := range []protoreflect.Name{"PveChallengeResp", "ArenaChallengeResp", "CrossBossChallengeResp"} {
		f := msgs.ByName(name).Fields().ByNumber(10)
		if f == nil || f.Name() != "replay_id" || f.Kind() != protoreflect.StringKind {
			t.Fatal(name)
		}
	}
}
