package main

import (
	"context"
	"flag"
	"log"
	"os"
	"os/signal"
	"syscall"
	"time"

	"card-game-server/internal/allinone"
)

func main() {
	var o allinone.Options
	flag.StringVar(&o.ConfigDir, "config", "configs", "JSON directory")
	flag.StringVar(&o.HTTPAddr, "http", "127.0.0.1:9000", "login and admin address")
	flag.StringVar(&o.TCPAddr, "tcp", "127.0.0.1:9001", "TCP gate address")
	flag.StringVar(&o.WSAddr, "ws", "127.0.0.1:9002", "WebSocket gate address")
	flag.DurationVar(&o.HeartbeatTimeout, "heartbeat", 60*time.Second, "gate idle timeout")
	flag.Parse()
	o.AdminToken = os.Getenv("ADMIN_TOKEN")
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	s, err := allinone.Start(o)
	if err != nil {
		log.Fatal(err)
	}
	log.Printf("Login %s/api/v1/login  TCP %s  WS %s", s.HTTPAddr, s.TCPAddr, s.WSAddr)
	select {
	case <-ctx.Done():
	case err = <-s.Errors():
		log.Printf("listener: %v", err)
	}
	if shutdownErr := s.Shutdown(context.Background()); shutdownErr != nil {
		log.Fatal(shutdownErr)
	}
	if err != nil {
		os.Exit(1)
	}
}
