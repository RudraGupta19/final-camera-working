package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

type Recorder struct {
	CV40        *CV40
	EcurlPath   string
	SessionRoot string

	active  bool
	session *Session
	recCmd  *exec.Cmd
	recPID  int
	startTS time.Time
	stopTS  time.Time
}

type Session struct {
	ID       string
	RootDir  string
	VideoDir string
	LogDir   string
}

type Manifest struct {
	SessionID string `json:"sessionId"`
	State     string `json:"state"`
	Video     struct {
		Filename   string `json:"filename"`
		FullPath   string `json:"fullPath"`
		Bytes      int64  `json:"bytes"`
		StartTs    string `json:"startTs"`
		EndTs      string `json:"endTs"`
		DurationMs int64  `json:"durationMs"`
	} `json:"video"`
}

func (r *Recorder) NewSession() (*Session, error) {
	sid, err := NewSessionID()
	if err != nil {
		return nil, err
	}
	root := filepath.Join(r.SessionRoot, sid)
	video := filepath.Join(root, "video")
	logs := filepath.Join(root, "logs")
	if err := MustMkdir(video); err != nil {
		return nil, err
	}
	if err := MustMkdir(logs); err != nil {
		return nil, err
	}
	return &Session{ID: sid, RootDir: root, VideoDir: video, LogDir: logs}, nil
}

func (r *Recorder) Start() (*Session, error) {
	if r.active {
		return nil, fmt.Errorf("already recording")
	}
	s, err := r.NewSession()
	if err != nil {
		return nil, err
	}

	cmd := exec.Command(r.EcurlPath,
		"rec",
		"cv40:/0/camera/0/file",
		"-d", "media=video/mp4",
		"-d", fmt.Sprintf("location=%s", s.VideoDir),
	)

	outFile, _ := os.OpenFile(filepath.Join(s.LogDir, "ecurl_rec.log"), os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	cmd.Stdout = outFile
	cmd.Stderr = outFile

	r.startTS = NowUTC()
	if err := startProcessNewGroup(cmd); err != nil {
		return nil, err
	}

	r.recCmd = cmd
	r.recPID = cmd.Process.Pid
	r.session = s
	r.active = true

	r.CV40.Events.Log("record_rec_started", map[string]any{
		"sessionId": s.ID,
		"pid":       r.recPID,
		"videoDir":  s.VideoDir,
	})

	return s, nil
}

func (r *Recorder) Stop() (string, int64, error) {
	if !r.active || r.recCmd == nil || r.session == nil {
		return "", 0, fmt.Errorf("not recording")
	}

	r.stopTS = NowUTC()

	r.CV40.Events.Log("record_stop_requested", map[string]any{
		"sessionId": r.session.ID,
		"pid":       r.recPID,
	})

	err := stopRecProcess(r.recPID, 8*time.Second)
	r.CV40.Events.Log("record_rec_stop_result", map[string]any{
		"sessionId": r.session.ID,
		"pid":       r.recPID,
		"error":     errString(err),
	})

	time.Sleep(1200 * time.Millisecond)

	// Poll for MP4 appearance up to ~5s
	var mp4Path string
	var bytes int64
	var ferr error
	deadline := time.Now().Add(5 * time.Second)
	for {
		mp4Path, bytes, _, ferr = FindNewestFile(r.session.VideoDir, "*.mp4")
		if ferr == nil && mp4Path != "" {
			break
		}
		if time.Now().After(deadline) {
			return "", 0, ferr
		}
		time.Sleep(200 * time.Millisecond)
	}

	manifest := Manifest{
		SessionID: r.session.ID,
		State:     string(StateSESSIONACTIVE),
	}
	manifest.Video.Filename = filepath.Base(mp4Path)
	manifest.Video.FullPath = mp4Path
	manifest.Video.Bytes = bytes
	manifest.Video.StartTs = r.startTS.Format(time.RFC3339Nano)
	manifest.Video.EndTs = r.stopTS.Format(time.RFC3339Nano)
	manifest.Video.DurationMs = r.stopTS.Sub(r.startTS).Milliseconds()

	manPath := filepath.Join(r.session.VideoDir, "recording_manifest.json")
	if werr := WriteJSONFile(manPath, manifest); werr != nil {
		return "", 0, werr
	}

	r.CV40.Events.Log("record_manifest_written", map[string]any{
		"sessionId": r.session.ID,
		"manifest":  manPath,
		"mp4":       mp4Path,
		"bytes":     bytes,
	})

	r.active = false
	r.recCmd = nil
	r.recPID = 0
	r.session = nil

	return mp4Path, bytes, nil
}

func errString(err error) string {
	if err == nil {
		return ""
	}
	return err.Error()
}
