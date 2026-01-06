package main

import (
	"flag"
	"log"
)

func main() {
	cfgPath := flag.String("config", "config.json", "path to config.json")
	flag.Parse()

	cfg, err := LoadConfig(*cfgPath)
	if err != nil {
		log.Fatalf("load config: %v", err)
	}

	// Event logs are stored under Sessions root
	events := NewEventLogger(cfg.SessionRoot)
	defer events.Close()

	app := NewApp(cfg, events)
	if err := app.Start(); err != nil {
		log.Fatalf("server error: %v", err)
	}
}
