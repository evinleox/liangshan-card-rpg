package node

import (
	"card-game-server/internal/admin"
	"card-game-server/internal/game/module/mail"
	"card-game-server/internal/gate"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"context"
	"net/http"
)

type notification struct {
	UID  int64
	Cmd  pb.CmdID
	Data []byte
}

func bindPush(m *http.ServeMux, g *gate.Server, key string) {
	internal := http.NewServeMux()
	bind(internal, "online-ids", func(context.Context, empty) ([]int64, error) { return g.OnlineUIDs(), nil })
	bind(internal, "push", func(_ context.Context, n notification) (empty, error) {
		if n.UID == 0 {
			g.Broadcast(n.Cmd, n.Data)
		} else {
			g.PushToUID(n.UID, n.Cmd, n.Data)
		}
		return empty{}, nil
	})
	m.Handle("/internal/", http.StripPrefix("/internal", protect(internal, key)))
}
func (p peer) OnlineUIDs() []int64 {
	var ids []int64
	_ = p.call(context.Background(), "online-ids", empty{}, &ids)
	return ids
}
func (p peer) PushToUID(uid int64, cmd pb.CmdID, b []byte) {
	_ = p.call(context.Background(), "push", notification{uid, cmd, b}, &empty{})
}
func (p peer) Broadcast(cmd pb.CmdID, b []byte) { p.PushToUID(0, cmd, b) }
func (p peer) Ready(id int64)                   { _ = p.call(context.Background(), "ready", id, &empty{}) }
func bindOps(m *http.ServeMux, ops admin.Ops) {
	bind(m, "send-mail", func(ctx context.Context, q mail.SendRequest) (admin.Result, error) { return ops.Send(ctx, q), nil })
	bind(m, "announce", func(ctx context.Context, q admin.Announcement) (admin.Result, error) {
		return ops.Broadcast(ctx, q), nil
	})
}
func (p peer) ops() admin.Ops {
	call := func(ctx context.Context, path string, q any) admin.Result {
		var v admin.Result
		if p.call(ctx, path, q, &v) != nil {
			v.Code = errcode.ERR_INTERNAL
		}
		return v
	}
	return admin.Ops{
		Send:      func(ctx context.Context, q mail.SendRequest) admin.Result { return call(ctx, "send-mail", q) },
		Broadcast: func(ctx context.Context, q admin.Announcement) admin.Result { return call(ctx, "announce", q) },
	}
}
