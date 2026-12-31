package main

import (
	"context"
	"errors"
	"flag"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/shiver-light/folio/server/internal/config"
	"github.com/shiver-light/folio/server/internal/db"
	"github.com/shiver-light/folio/server/internal/httpapi"
	"github.com/shiver-light/folio/server/internal/logger"
	"github.com/shiver-light/folio/server/internal/storage"
)

func main() {
	configPath := flag.String("config", os.Getenv("FOLIO_CONFIG_PATH"), "Path to YAML configuration file")
	flag.Parse()

	cfg, err := config.Load(*configPath)
	if err != nil {
		panic(err)
	}

	log := logger.New(cfg.Logging.Level, cfg.Logging.Format, os.Stdout)
	ctx := context.Background()

	store, err := db.OpenSQLite(ctx, cfg.Database.DSN)
	if err != nil {
		log.Error("failed to open database", "error", err)
		os.Exit(1)
	}
	defer func() { _ = store.Close() }()

	var objects storage.ObjectStorage
	switch cfg.Storage.Driver {
	case "cos":
		objects, err = storage.NewTencentCOS(storage.COSConfig{
			Bucket:    cfg.Storage.COS.Bucket,
			Region:    cfg.Storage.COS.Region,
			Prefix:    cfg.Storage.COS.Prefix,
			Endpoint:  cfg.Storage.COS.Endpoint,
			SecretID:  cfg.Storage.COS.SecretID,
			SecretKey: cfg.Storage.COS.SecretKey,
		})
	default:
		objects, err = storage.NewLocal(cfg.Storage.LocalRoot)
	}
	if err != nil {
		log.Error("failed to initialize object storage", "driver", cfg.Storage.Driver, "error", err)
		os.Exit(1)
	}

	api := httpapi.NewServer(cfg, store, objects, log)
	srv := &http.Server{
		Addr:         cfg.Server.Addr,
		Handler:      api.Handler(),
		ReadTimeout:  cfg.Server.ReadTimeout(),
		WriteTimeout: cfg.Server.WriteTimeout(),
	}

	go func() {
		log.Info("folio server listening", "addr", cfg.Server.Addr)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Error("server exited with error", "error", err)
			os.Exit(1)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Error("graceful shutdown error", "error", err)
	}
}
