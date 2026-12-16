// Package node wires the four independent services over persistent HTTP RPC.
// POST operations are never retried by the application.
package node

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"time"

	"card-game-server/internal/gate"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

type peer struct {
	addr, secret string
	client       *http.Client
}

func newPeer(addr, key string) peer {
	return peer{"http://" + addr, key, &http.Client{Timeout: 12 * time.Second, Transport: &http.Transport{MaxIdleConnsPerHost: 32, IdleConnTimeout: time.Minute}, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}}
}
func (p peer) call(ctx context.Context, path string, q, out any) error {
	data, err := json.Marshal(q)
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, "POST", p.addr+"/"+path, bytes.NewReader(data))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+p.secret)
	res, err := p.client.Do(req)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	if res.StatusCode == 404 {
		return repo.ErrNotFound
	}
	if res.StatusCode != 200 {
		return errors.New("node RPC failed")
	}
	return json.NewDecoder(io.LimitReader(res.Body, 8<<20)).Decode(out)
}
func protect(h http.Handler, key string) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if key == "" || subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+key)) != 1 {
			w.WriteHeader(http.StatusForbidden)
			return
		}
		h.ServeHTTP(w, r)
	})
}
func bind[Q, R any](mux *http.ServeMux, path string, fn func(context.Context, Q) (R, error)) {
	mux.HandleFunc("POST /"+path, func(w http.ResponseWriter, r *http.Request) {
		var q Q
		if json.NewDecoder(http.MaxBytesReader(w, r.Body, 8<<20)).Decode(&q) != nil {
			w.WriteHeader(400)
			return
		}
		v, err := fn(r.Context(), q)
		if errors.Is(err, repo.ErrNotFound) {
			w.WriteHeader(404)
			return
		}
		if err != nil {
			w.WriteHeader(500)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(v)
	})
}

type empty struct{}
type ticket struct {
	UID   int64
	Token string
}
type request struct {
	UID  int64
	Cmd  pb.CmdID
	Data []byte
}
type toggle struct {
	Name    string
	Enabled bool
}

func (p peer) Consume(id int64, token string) errcode.Code {
	var code errcode.Code
	if p.call(context.Background(), "consume", ticket{id, token}, &code) != nil {
		return errcode.ERR_SERVER_BUSY
	}
	return code
}
func (p peer) Online(ctx context.Context, id int64) errcode.Code {
	var code errcode.Code
	if p.call(ctx, "online", id, &code) != nil {
		return errcode.ERR_SERVER_BUSY
	}
	return code
}
func (p peer) Offline(ctx context.Context, id int64) error {
	return p.call(ctx, "offline", id, &empty{})
}
func (p peer) Request(ctx context.Context, id int64, cmd pb.CmdID, data []byte) ([]byte, error) {
	var out []byte
	err := p.call(ctx, "request", request{id, cmd, data}, &out)
	return out, err
}
func (p peer) Toggle(ctx context.Context, name string, on bool) error {
	return p.call(ctx, "toggle", toggle{name, on}, &empty{})
}
func (p peer) Reload(ctx context.Context) error { return p.call(ctx, "reload", empty{}, &empty{}) }
func bindGame(m *http.ServeMux, g gate.Game) {
	bind(m, "online", func(ctx context.Context, id int64) (errcode.Code, error) { return g.Online(ctx, id), nil })
	bind(m, "offline", func(ctx context.Context, id int64) (empty, error) { return empty{}, g.Offline(ctx, id) })
	bind(m, "request", func(ctx context.Context, q request) ([]byte, error) { return g.Request(ctx, q.UID, q.Cmd, q.Data) })
}
