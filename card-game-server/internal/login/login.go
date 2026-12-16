// Package login issues one-time credentials and exposes administrative controls.
package login

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"

	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"

	"golang.org/x/crypto/bcrypt"
)

const TokenTTL = 5 * time.Minute

type Accounts interface {
	repo.AccountRepo
	LookupAccount(context.Context, string) (int64, string, error)
}
type ticket struct {
	uid     int64
	expires time.Time
}

type Admin interface {
	Toggle(context.Context, string, bool) error
	Reload(context.Context) error
}
type Service struct {
	Tickets  repo.TokenRepo
	Admin    Admin
	accounts Accounts
	tcp, ws  string
	now      func() time.Time
	mu       sync.Mutex
	tokens   map[string]ticket
}

func New(db Accounts, tcp, ws string) *Service {
	return &Service{accounts: db, tcp: tcp, ws: ws, now: time.Now, tokens: make(map[string]ticket)}
}

func randomID() (string, error) {
	var b [32]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(b[:]), nil
}

func (s *Service) issue(uid int64) (string, error) {
	token, err := randomID()
	if err != nil {
		return "", err
	}
	if s.Tickets != nil {
		return token, s.Tickets.PutToken(context.Background(), uid, token, TokenTTL)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	for k, v := range s.tokens {
		if !now.Before(v.expires) {
			delete(s.tokens, k)
		}
	}
	s.tokens[token] = ticket{uid, now.Add(TokenTTL)}
	return token, nil
}

func (s *Service) Consume(uid int64, token string) errcode.Code {
	if s.Tickets != nil {
		ok, err := s.Tickets.ConsumeToken(context.Background(), uid, token)
		if err != nil {
			return errcode.ERR_INTERNAL
		}
		if !ok {
			return errcode.ERR_TOKEN_INVALID
		}
		return errcode.OK
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	t, ok := s.tokens[token]
	if !ok || uid != t.uid {
		return errcode.ERR_TOKEN_INVALID
	}
	delete(s.tokens, token)
	if !s.now().Before(t.expires) {
		return errcode.ERR_TOKEN_EXPIRED
	}
	return errcode.OK
}

func (s *Service) authenticate(ctx context.Context, name, password string) (int64, errcode.Code) {
	uid, hash, err := s.accounts.LookupAccount(ctx, name)
	if errors.Is(err, repo.ErrNotFound) {
		encoded, e := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
		if e != nil {
			return 0, errcode.ERR_INTERNAL
		}
		uid, err = s.accounts.GetOrCreate(ctx, name, string(encoded))
		if err == nil {
			return uid, errcode.OK
		}
		if !errors.Is(err, repo.ErrPassword) {
			return 0, errcode.ERR_INTERNAL
		}
		// A simultaneous registration won. Compare against its salted hash.
		uid, hash, err = s.accounts.LookupAccount(ctx, name)
	}
	if err != nil {
		return 0, errcode.ERR_INTERNAL
	}
	if bcrypt.CompareHashAndPassword([]byte(hash), []byte(password)) != nil {
		return 0, errcode.ERR_PASSWORD_INVALID
	}
	return uid, errcode.OK
}

type Response struct {
	Code  errcode.Code `json:"code"`
	UID   int64        `json:"uid,omitempty"`
	Token string       `json:"token,omitempty"`
	TCP   string       `json:"tcp_addr,omitempty"`
	WS    string       `json:"ws_addr,omitempty"`
}

func write(w http.ResponseWriter, status int, v Response) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}
func decode(w http.ResponseWriter, r *http.Request, v any) bool {
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096))
	d.DisallowUnknownFields()
	return d.Decode(v) == nil && d.Decode(new(any)) == io.EOF
}
func (s *Service) login(w http.ResponseWriter, r *http.Request) {
	var q struct {
		Account, Password string
		Guest             bool
	}
	if !decode(w, r, &q) {
		write(w, 400, Response{Code: errcode.ERR_INVALID_ARGUMENT})
		return
	}
	if q.Guest {
		id, err := randomID()
		if err != nil {
			write(w, 500, Response{Code: errcode.ERR_INTERNAL})
			return
		}
		q.Account = "guest-" + id
		q.Password = id
	}
	if strings.TrimSpace(q.Account) == "" || len(q.Account) > 64 {
		write(w, 400, Response{Code: errcode.ERR_ACCOUNT_INVALID})
		return
	}
	if len(q.Password) == 0 || len(q.Password) > 72 {
		write(w, 400, Response{Code: errcode.ERR_PASSWORD_INVALID})
		return
	}
	uid, code := s.authenticate(r.Context(), q.Account, q.Password)
	if code != errcode.OK {
		write(w, 200, Response{Code: code})
		return
	}
	token, err := s.issue(uid)
	if err != nil {
		write(w, 500, Response{Code: errcode.ERR_INTERNAL})
		return
	}
	write(w, 200, Response{UID: uid, Token: token, TCP: s.tcp, WS: s.ws})
}

func (s *Service) Handler(store *config.Store, gate *router.FeatureGate, dir, secret string) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("POST /api/v1/login", s.login)
	admin := func(path string, fn func(http.ResponseWriter, *http.Request) errcode.Code) {
		mux.HandleFunc("POST /admin/"+path, func(w http.ResponseWriter, r *http.Request) {
			host, _, _ := net.SplitHostPort(r.RemoteAddr)
			allowed := net.ParseIP(host).IsLoopback() && r.Header.Get("Origin") == ""
			if secret != "" {
				allowed = subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+secret)) == 1
			}
			if !allowed {
				write(w, 403, Response{Code: errcode.ERR_AUTH_REQUIRED})
				return
			}
			code := fn(w, r)
			status := 200
			if code != errcode.OK {
				status = 400
			}
			write(w, status, Response{Code: code})
		})
	}
	admin("module/toggle", func(w http.ResponseWriter, r *http.Request) errcode.Code {
		var q struct {
			Module  string
			Enabled *bool
		}
		if !decode(w, r, &q) || q.Enabled == nil {
			return errcode.ERR_INVALID_ARGUMENT
		}
		if _, ok := store.Current().Modules()[q.Module]; !ok {
			return errcode.ERR_CONFIG_NOT_FOUND
		}
		if s.Admin != nil && s.Admin.Toggle(r.Context(), q.Module, *q.Enabled) != nil {
			return errcode.ERR_INTERNAL
		}
		gate.SetEnabled(q.Module, *q.Enabled)
		return errcode.OK
	})
	admin("config/reload", func(w http.ResponseWriter, r *http.Request) errcode.Code {
		if r.ContentLength != 0 && !decode(w, r, &struct{}{}) {
			return errcode.ERR_INVALID_ARGUMENT
		}
		if s.Admin != nil {
			if _, err := config.Load(dir); err != nil {
				return errcode.ERR_INVALID_ARGUMENT
			}
			if err := s.Admin.Reload(r.Context()); err != nil {
				return errcode.ERR_INTERNAL
			}
		}
		if err := store.Reload(dir); err != nil {
			return errcode.ERR_INVALID_ARGUMENT
		}
		return errcode.OK
	})
	return mux
}
