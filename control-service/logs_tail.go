package main

import (
	"bufio"
	"encoding/json"
	"os"
)

// readLastJSONLines reads the last N JSONL lines from a file and decodes each
func readLastJSONLines(path string, n int) ([]map[string]any, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()

	// Simple approach: read all lines; for typical logs this is fine. Can be optimized later.
	var lines []string
	s := bufio.NewScanner(f)
	// Allow long lines
	buf := make([]byte, 0, 256*1024)
	s.Buffer(buf, 2*1024*1024)
	for s.Scan() {
		lines = append(lines, s.Text())
	}
	if err := s.Err(); err != nil {
		return nil, err
	}
	start := 0
	if len(lines) > n {
		start = len(lines) - n
	}
	var out []map[string]any
	for _, ln := range lines[start:] {
		var m map[string]any
		if err := json.Unmarshal([]byte(ln), &m); err == nil {
			out = append(out, m)
		}
	}
	return out, nil
}
