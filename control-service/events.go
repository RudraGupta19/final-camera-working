package main

import (
	"bufio"
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"time"
)

type EventLogger struct {
	mu     sync.Mutex
	root   string
	file   *os.File
	writer *bufio.Writer
}

func NewEventLogger(sessionRoot string) *EventLogger {
	_ = MustMkdir(sessionRoot)
	latestDir := filepath.Join(sessionRoot, "_latest")
	_ = MustMkdir(latestDir)

	f, _ := os.OpenFile(filepath.Join(latestDir, "events.jsonl"), os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	return &EventLogger{
		root:   sessionRoot,
		file:   f,
		writer: bufio.NewWriterSize(f, 256*1024),
	}
}

func (l *EventLogger) Close() {
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.writer != nil {
		_ = l.writer.Flush()
	}
	if l.file != nil {
		_ = l.file.Close()
	}
}

func (l *EventLogger) Log(eventType string, fields map[string]any) {
	l.mu.Lock()
	defer l.mu.Unlock()

	obj := map[string]any{
		"ts":   time.Now().UTC().Format(time.RFC3339Nano),
		"type": eventType,
	}
	for k, v := range fields {
		obj[k] = v
	}

	b, _ := json.Marshal(obj)
	_, _ = l.writer.Write(b)
	_, _ = l.writer.WriteString("\n")
	_ = l.writer.Flush()
}
