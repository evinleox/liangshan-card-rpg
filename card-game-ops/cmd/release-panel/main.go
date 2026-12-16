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

	"card-game-ops/internal/ops"
	"card-game-ops/internal/web"
)

func envOr(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func main() {
	addr := flag.String("addr", envOr("RELEASE_ADDR", ":9091"), "Release Panel HTTP listen address")
	dataDir := flag.String("data", envOr("RELEASE_DATA_DIR", "./data/release"), "Release panel data directory (nodes, packages, audit)")
	relPass := flag.String("pass", envOr("RELEASE_PASS", ""), "Optional DevOps release panel passphrase")
	flag.Parse()

	srv, err := ops.New(ops.Options{
		DataDir:   *dataDir,
		PanelPass: *relPass,
	})
	if err != nil {
		log.Fatalf("init release-panel: %v", err)
	}

	httpSrv := &http.Server{
		Addr:              *addr,
		Handler:           srv.ReleaseHandler(web.ReleaseHandler()),
		ReadHeaderTimeout: 10 * time.Second,
	}
	go func() {
		log.Printf("[运维版本发布平台] listening on http://localhost%s (data=%s)", *addr, *dataDir)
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
