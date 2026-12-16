package main

import (
	"context"
	"flag"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"card-game-ops/internal/agent"
)

func envOr(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func main() {
	addr := flag.String("addr", envOr("AGENT_ADDR", ":9900"), "Agent HTTP listen address")
	nodeID := flag.String("id", envOr("AGENT_NODE_ID", "node-1"), "Unique node ID (e.g. gate-1, cross-1)")
	role := flag.String("role", envOr("AGENT_ROLE", "allinone"), "Node role (gate|game|cross|login|allinone)")
	workDir := flag.String("workdir", envOr("AGENT_WORKDIR", "./agent_data"), "Directory for staged & deployed releases")
	token := flag.String("token", envOr("AGENT_TOKEN", ""), "Bearer auth token required by ops-panel")
	adminURL := flag.String("admin-url", envOr("LOCAL_ADMIN_URL", ""), "Local game admin URL for reload command")
	adminSecret := flag.String("admin-secret", envOr("LOCAL_ADMIN_SECRET", ""), "Bearer secret for local game admin")
	flag.Parse()

	a, err := agent.New(agent.Config{
		NodeID:      *nodeID,
		Role:        *role,
		WorkDir:     *workDir,
		Token:       *token,
		AdminURL:    *adminURL,
		AdminSecret: *adminSecret,
	})
	if err != nil {
		log.Fatalf("init deploy-agent: %v", err)
	}

	httpSrv := &http.Server{
		Addr:              *addr,
		Handler:           a.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
	}
	go func() {
		log.Printf("Deploy Agent [%s/%s] listening on %s (workdir=%s)", *nodeID, *role, *addr, *workDir)
		if err := httpSrv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("listen: %v", err)
		}
	}()

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)
	<-sig
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = httpSrv.Shutdown(ctx)
}
