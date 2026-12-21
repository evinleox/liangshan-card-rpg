package tests

import (
	"card-game-server/internal/node"
	"context"
	"net"
	"net/http"
	"testing"
	"time"
)

// Each node owns separate stores and handlers. The only shared state is the
// environment and the configuration directory. All traffic goes through sockets.
func TestFourNodes(t *testing.T) {
	dir := e2eTables(t)
	key := t.Name()
	for k, v := range map[string]string{"CONFIG_DIR": dir, "STORAGE_DRIVER": "memory", "RPC_SECRET": key, "ADMIN_TOKEN": key, "PUBLIC_TCP_ADDR": "", "PUBLIC_WS_URL": "", "HEARTBEAT_TIMEOUT": "60s"} {
		t.Setenv(k, v)
	}
	addresses := map[string]string{}
	var listeners []net.Listener
	for _, name := range []string{"LOGIN_ADDR", "GATE_TCP_ADDR", "GATE_WS_ADDR", "GAME_ADDR", "CROSS_ADDR"} {
		l, err := net.Listen("tcp", "127.0.0.1:0")
		must(t, err)
		listeners = append(listeners, l)
		addresses[name] = l.Addr().String()
		t.Setenv(name, addresses[name])
	}
	for _, l := range listeners {
		must(t, l.Close())
	}
	for _, n := range []struct{ role, addr string }{{"cross", "CROSS_ADDR"}, {"game", "GAME_ADDR"}, {"login", "LOGIN_ADDR"}, {"gate", "GATE_WS_ADDR"}} {
		ctx, cancel := context.WithCancel(context.Background())
		done := make(chan error, 1)
		go func() { done <- node.Run(ctx, n.role); close(done) }()
		t.Cleanup(func() {
			cancel()
			if err := <-done; err != nil {
				t.Error(n.role, err)
			}
		})
		deadline := time.Now().Add(15 * time.Second)
		for {
			select {
			case err := <-done:
				t.Fatalf("%s exited early: %v", n.role, err)
			default:
			}
			conn, err := net.DialTimeout("tcp", addresses[n.addr], 100*time.Millisecond)
			if err == nil {
				conn.Close()
				break
			}
			if time.Now().After(deadline) {
				t.Fatal(n.role, err)
			}
			time.Sleep(10 * time.Millisecond)
		}
		if n.role == "game" {
			resp, err := http.Post("http://"+addresses[n.addr]+"/online", "application/json", nil)
			must(t, err)
			resp.Body.Close()
			if resp.StatusCode != 403 {
				t.Fatal("unprotected game RPC")
			}
		}
		if n.role == "gate" {
			gameURL := "http://" + addresses["GAME_ADDR"] + "/admin/"
			post(t, gameURL+"mail/send", `{"target_uid":10001,"title":"定向投递"}`, key, 200)
			post(t, gameURL+"broadcast", `{"content":"开服"}`, key, 200)
			post(t, gameURL+"broadcast", `{"content":"未授权"}`, "", 403)
			journey(t, dir, key, cluster{"http://" + addresses["LOGIN_ADDR"], addresses["GATE_TCP_ADDR"], "ws://" + addresses[n.addr] + "/ws", nil, func(ctx context.Context) error {
				cancel()
				select {
				case err := <-done:
					return err
				case <-ctx.Done():
					return ctx.Err()
				}
			}})
		}
	}
}
