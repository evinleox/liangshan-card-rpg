// Package admin serves the operator endpoints on Login and Game.
package admin

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"io"
	"net"
	"net/http"

	"card-game-server/internal/game/module/mail"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
)

type Result struct {
	Code   errcode.Code `json:"code"`
	MailID int64        `json:"mail_id,omitempty"`
}
type Announcement struct {
	Content string `json:"content"`
}
type Ops struct {
	Send      func(context.Context, mail.SendRequest) Result
	Broadcast func(context.Context, Announcement) Result
}

func Wrap(base http.Handler, secret string, ops Ops) http.Handler {
	mux := http.NewServeMux()
	mux.Handle("/", base)
	// Only an explicit zero may authorize a global delivery.
	type delivery struct {
		Target                 *int64 `json:"target_uid"`
		Title, Content, Sender string
		Attachments            []config.Reward
	}
	bind(mux, secret, "/admin/mail/send", func(ctx context.Context, v delivery) Result {
		if v.Target == nil || *v.Target < 0 {
			return Result{Code: errcode.ERR_INVALID_ARGUMENT}
		}
		return ops.Send(ctx, mail.SendRequest{TargetUID: *v.Target, Title: v.Title, Content: v.Content, Sender: v.Sender, Attachments: v.Attachments})
	})
	bind(mux, secret, "/admin/broadcast", ops.Broadcast)
	return mux
}
func bind[T any](mux *http.ServeMux, secret, path string, handle func(context.Context, T) Result) {
	mux.HandleFunc("POST "+path, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		write := func(status int, v Result) { w.WriteHeader(status); _ = json.NewEncoder(w).Encode(v) }
		host, _, _ := net.SplitHostPort(r.RemoteAddr)
		allowed := net.ParseIP(host).IsLoopback() && r.Header.Get("Origin") == ""
		if secret != "" {
			allowed = subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+secret)) == 1
		}
		if !allowed {
			write(403, Result{Code: errcode.ERR_AUTH_REQUIRED})
			return
		}
		var q T
		d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 65536))
		d.DisallowUnknownFields()
		if d.Decode(&q) != nil || d.Decode(new(any)) != io.EOF {
			write(400, Result{Code: errcode.ERR_INVALID_ARGUMENT})
			return
		}
		result := handle(r.Context(), q)
		status := 200
		if result.Code != 0 {
			status = 400
		}
		if result.Code == errcode.ERR_INTERNAL {
			status = 500
		}
		write(status, result)
	})
}
