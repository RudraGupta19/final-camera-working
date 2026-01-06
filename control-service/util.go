package main

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"time"
)

func MustMkdir(path string) error {
	return os.MkdirAll(path, 0o755)
}

func NowUTC() time.Time { return time.Now().UTC() }

func NewSessionID() (string, error) {
	var b [8]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return time.Now().UTC().Format("20060102T150405Z") + "-" + hex.EncodeToString(b[:]), nil
}

func WriteJSONFile(path string, v any) error {
	if err := MustMkdir(filepath.Dir(path)); err != nil {
		return err
	}
	b, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, b, 0o644)
}

// FindNewestFile returns newest matching file in dir with glob pattern (e.g., "*.mp4")
func FindNewestFile(dir, pattern string) (string, int64, fs.FileInfo, error) {
	glob := filepath.Join(dir, pattern)
	matches, err := filepath.Glob(glob)
	if err != nil {
		return "", 0, nil, err
	}
	if len(matches) == 0 {
		return "", 0, nil, errors.New("no files match")
	}
	var newest string
	var newestInfo fs.FileInfo
	var newestMod time.Time
	for _, p := range matches {
		info, err := os.Stat(p)
		if err != nil {
			continue
		}
		if info.ModTime().After(newestMod) {
			newest = p
			newestInfo = info
			newestMod = info.ModTime()
		}
	}
	if newest == "" {
		return "", 0, nil, errors.New("no stat-able matches")
	}
	return newest, newestInfo.Size(), newestInfo, nil
}
