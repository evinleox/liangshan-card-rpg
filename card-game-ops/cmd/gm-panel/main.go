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
	addr := flag.String("addr", envOr("GM_ADDR", ":9090"), "GM Panel HTTP listen address")
	configDir := flag.String("configs", envOr("GM_CONFIG_DIR", "../card-game-server/configs"), "Path to game configs/*.json directory")
	dataDir := flag.String("data", envOr("GM_DATA_DIR", "./data/gm"), "GM panel data directory (backups, audit)")
	adminURL := flag.String("admin-url", envOr("GAME_ADMIN_URL", "http://127.0.0.1:8080"), "Game server admin URL")
	adminSecret := flag.String("admin-secret", envOr("GAME_ADMIN_SECRET", ""), "Bearer secret for game /admin/*")
	gmPass := flag.String("pass", envOr("GM_PASS", ""), "Optional GM web access passphrase")
	flag.Parse()

	srv, err := ops.New(ops.Options{
		ConfigDir:   *configDir,
		DataDir:     *dataDir,
		AdminURL:    *adminURL,
		AdminSecret: *adminSecret,
		PanelPass:   *gmPass,
	})
	if err != nil {
		log.Fatalf("init gm-panel: %v", err)
	}

	httpSrv := &http.Server{
		Addr:              *addr,
		Handler:           srv.GMHandler(web.GMHandler()),
		ReadHeaderTimeout: 10 * time.Second,
	}
	go func() {
		log.Printf("[策划 GM 平台] listening on http://localhost%s (configs=%s, game_admin=%s)", *addr, *configDir, *adminURL)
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
