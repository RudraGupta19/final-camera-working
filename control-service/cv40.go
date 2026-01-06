package main

import (
	"bytes"
	"context"
	"os/exec"
	"time"
)

type CV40 struct {
	EcurlPath string
	Events    *EventLogger
}

type EcurlResult struct {
	Stdout     string
	Stderr     string
	ExitCode   int
	DurationMs int64
}

func (c *CV40) Run(timeout time.Duration, args ...string) (*EcurlResult, error) {
	start := time.Now()
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()

	cmd := exec.CommandContext(ctx, c.EcurlPath, args...)
	var outb, errb bytes.Buffer
	cmd.Stdout = &outb
	cmd.Stderr = &errb

	err := cmd.Run()
	dur := time.Since(start)

	exitCode := 0
	if cmd.ProcessState != nil {
		exitCode = cmd.ProcessState.ExitCode()
	}

	res := &EcurlResult{
		Stdout:     outb.String(),
		Stderr:     errb.String(),
		ExitCode:   exitCode,
		DurationMs: dur.Milliseconds(),
	}

	c.Events.Log("ecurl_exec", map[string]any{
		"args":       args,
		"stdout":     res.Stdout,
		"stderr":     res.Stderr,
		"exitCode":   res.ExitCode,
		"durationMs": res.DurationMs,
	})

	return res, err
}
