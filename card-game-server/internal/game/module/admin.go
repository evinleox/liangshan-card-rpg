package module

import (
	"card-game-server/internal/admin"
	"card-game-server/internal/game/module/mail"
	"context"
)

func (r *Registry) Ops() admin.Ops {
	return admin.Ops{
		Send: func(ctx context.Context, q mail.SendRequest) admin.Result {
			id, code := r.Mail.Send(ctx, q)
			return admin.Result{Code: code, MailID: id}
		},
		Broadcast: func(_ context.Context, q admin.Announcement) admin.Result {
			return admin.Result{Code: r.Chat.System(q.Content)}
		},
	}
}
