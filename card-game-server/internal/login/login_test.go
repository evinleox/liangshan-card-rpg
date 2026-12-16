package login

import (
	"context"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/errcode"
)

func TestTokenTTLAndConsumption(t *testing.T) {
	s := New(memory.New(), "", "")
	now := time.Unix(1000, 0)
	s.now = func() time.Time { return now }
	token, err := s.issue(42)
	if err != nil {
		t.Fatal(err)
	}
	if s.Consume(43, token) != errcode.ERR_TOKEN_INVALID {
		t.Fatal("wrong UID accepted")
	}
	now = now.Add(5*time.Minute - time.Nanosecond)
	results := make(chan errcode.Code, 20)
	var wg sync.WaitGroup
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func() { defer wg.Done(); results <- s.Consume(42, token) }()
	}
	wg.Wait()
	close(results)
	successes := 0
	for code := range results {
		if code == 0 {
			successes++
		} else if code != errcode.ERR_TOKEN_INVALID {
			t.Fatal(code)
		}
	}
	if successes != 1 {
		t.Fatal(successes)
	}
	token, err = s.issue(42)
	if err != nil {
		t.Fatal(err)
	}
	now = now.Add(5 * time.Minute)
	if s.Consume(42, token) != errcode.ERR_TOKEN_EXPIRED {
		t.Fatal("expired token accepted")
	}
}
func TestPasswordAndAdminBoundary(t *testing.T) {
	db := memory.New()
	s := New(db, "", "")
	ctx := context.Background()
	uid, code := s.authenticate(ctx, "sample", "fixture")
	if uid == 0 || code != 0 {
		t.Fatal(uid, code)
	}
	_, stored, err := db.LookupAccount(ctx, "sample")
	if err != nil || stored == "fixture" {
		t.Fatal("credential storage")
	}
	if _, code := s.authenticate(ctx, "sample", "different"); code != errcode.ERR_PASSWORD_INVALID {
		t.Fatal(code)
	}
	handler := s.Handler(nil, nil, "", "")
	for _, path := range []string{"config/reload", "module/toggle"} {
		q := httptest.NewRequest("POST", "/admin/"+path, strings.NewReader("{}"))
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, q)
		if w.Code != 403 {
			t.Fatal("remote admin without secret", w.Code)
		}
	}
}
