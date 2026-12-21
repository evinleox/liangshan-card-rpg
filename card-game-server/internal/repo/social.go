package repo

import (
	"card-game-server/pkg/pb"
	"context"
)

type DailyState struct {
	Day             string
	Activity        int32
	Progress        map[int32]int32
	Claimed, Chests map[int32]bool
}
type MailFlags struct {
	Read, Claimed, Deleted bool
	Expires                int64
}
type SocialState struct {
	WelcomePending bool
	Daily          DailyState
	Mail           map[int64]MailFlags
	Welcome        *pb.MailItem
	LastChatMS     int64
	ChatSent       bool
}

const ReplayLimit = 200
const RetentionSeconds = 7 * 24 * 60 * 60

// Social stores immutable mail deliveries and complete battle snapshots.
// Claim and deletion state live in the player's versioned transaction.
type Social interface {
	Deliver(context.Context, int64, *pb.MailItem) (int64, error)
	Inbox(context.Context, int64, int64) ([]*pb.MailItem, error)
	SaveReplay(context.Context, *pb.ReplayGetResp, int64) error
	Replay(context.Context, string, int64) (*pb.ReplayGetResp, error)
}
type Push interface {
	OnlineUIDs() []int64
	PushToUID(int64, pb.CmdID, []byte)
	Broadcast(pb.CmdID, []byte)
}
