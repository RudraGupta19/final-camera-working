package main

import (
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"time"
)

type Config struct {
	ListenAddr  string  `json:"listenAddr"`
	EcurlPath   string  `json:"ecurlPath"`
	SessionRoot string  `json:"sessionRoot"`
	ScratchRoot string  `json:"scratchRoot"`
	HdmiOutPath string  `json:"hdmiOutPath"`
	CanvasID    int     `json:"canvasId"`
	Framerate   float64 `json:"framerate"`
}

func LoadConfig(path string) (*Config, error) {
	var cfg Config
	b, err := osReadFile(path)
	if err != nil {
		return nil, err
	}
	if err := json.Unmarshal(b, &cfg); err != nil {
		return nil, err
	}
	return &cfg, nil
}

func osReadFile(path string) ([]byte, error) { return os.ReadFile(path) }

type App struct {
	cfg    *Config
	events *EventLogger

	cv40    *CV40
	overlay *Overlay
	rec     *Recorder
	ws      *WS

	stateMu   sync.Mutex
	state     AppState
	sessionId string
}

func NewApp(cfg *Config, events *EventLogger) *App {
	cv := &CV40{EcurlPath: cfg.EcurlPath, Events: events}
	ov := &Overlay{CV40: cv, HdmiOutPath: cfg.HdmiOutPath, CanvasID: cfg.CanvasID, Framerate: cfg.Framerate}
	ws := NewWS()
	rec := &Recorder{CV40: cv, EcurlPath: cfg.EcurlPath, SessionRoot: cfg.SessionRoot}
	return &App{cfg: cfg, events: events, cv40: cv, overlay: ov, rec: rec, ws: ws, state: StateIDLE}
}

func (a *App) Start() error {
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", a.ws.Handle(a))
	mux.HandleFunc("/api/app/boot", a.handleBoot)
	mux.HandleFunc("/api/record/start", a.handleRecordStart)
	mux.HandleFunc("/api/record/stop", a.handleRecordStop)
	mux.HandleFunc("/api/camera/colors", a.handleCameraColors)
	mux.HandleFunc("/api/camera/visuals", a.handleCameraVisuals)
	mux.HandleFunc("/api/camera/white", a.handleCameraWhite)
	mux.HandleFunc("/api/camera/exposure", a.handleCameraExposure)
	mux.HandleFunc("/api/camera/rgb", a.handleCameraRGB)
	mux.HandleFunc("/api/state", a.handleState)
	mux.HandleFunc("/api/logs/events", a.handleLogsEvents)

	srv := &http.Server{Addr: a.cfg.ListenAddr, Handler: withCORS(mux), ReadHeaderTimeout: 5 * time.Second}
	a.events.Log("server_start", map[string]any{"addr": a.cfg.ListenAddr})
	return srv.ListenAndServe()
}

func withCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(rw http.ResponseWriter, r *http.Request) {
		rw.Header().Set("Access-Control-Allow-Origin", "*")
		rw.Header().Set("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
		rw.Header().Set("Access-Control-Allow-Headers", "Content-Type")
		if r.Method == http.MethodOptions {
			rw.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(rw, r)
	})
}

func (a *App) getState() (AppState, string) {
	a.stateMu.Lock()
	defer a.stateMu.Unlock()
	return a.state, a.sessionId
}
func (a *App) setState(s AppState, sessionId string) {
	a.stateMu.Lock()
	a.state = s
	a.sessionId = sessionId
	a.stateMu.Unlock()
	a.broadcastState()
}
func (a *App) broadcastState() {
	s, sid := a.getState()
	a.ws.BroadcastJSON(map[string]any{"type": "state_change", "state": s, "sessionId": sid})
	a.events.Log("ws_broadcast", map[string]any{"state": s, "sessionId": sid})
}

func writeOK(rw http.ResponseWriter, obj any) {
	rw.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(rw).Encode(obj)
}
func writeFail(rw http.ResponseWriter, msg string, code int) {
	rw.Header().Set("Content-Type", "application/json")
	rw.WriteHeader(code)
	_ = json.NewEncoder(rw).Encode(map[string]any{"status": "failed", "error": msg})
}

func (a *App) handleLogsEvents(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	limit := 200
	if q := r.URL.Query().Get("limit"); q != "" {
		if n, err := strconv.Atoi(q); err == nil && n > 0 {
			limit = n
		}
	}
	latest := filepath.Join(a.cfg.SessionRoot, "_latest", "events.jsonl")
	lines, err := readLastJSONLines(latest, limit)
	if err != nil {
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	writeOK(rw, map[string]any{"status": "ok", "lines": lines})
}

// Handlers
func (a *App) handleState(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	s, sid := a.getState()
	writeOK(rw, map[string]any{"status": "ok", "state": s, "sessionId": sid})
}

func (a *App) handleBoot(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	a.events.Log("app_boot", nil)
	if err := a.overlay.ensureBoot(); err != nil {
		a.setState(StateIDLE, "")
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	if err := a.overlay.Detach(); err != nil {
		a.setState(StateIDLE, "")
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	a.setState(StateIDLE, "")
	writeOK(rw, map[string]any{"status": "ok"})
}

func (a *App) handleRecordStart(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	state, _ := a.getState()
	if state == StateRECORDING {
		writeFail(rw, "invalid_state", http.StatusConflict)
		return
	}
	if err := a.overlay.ensureBoot(); err != nil {
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	if err := a.overlay.Attach(); err != nil {
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	a.overlay.ShowREC()
	s, err := a.rec.Start()
	if err != nil {
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	a.setState(StateRECORDING, s.ID)
	writeOK(rw, map[string]any{"status": "ok", "sessionId": s.ID})
}

func (a *App) handleRecordStop(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	state, sid := a.getState()
	if state != StateRECORDING || sid == "" {
		writeFail(rw, "invalid_state", http.StatusConflict)
		return
	}
	_, _, err := a.rec.Stop()
	if err != nil {
		a.overlay.ShowStoppedToast()
		_ = a.overlay.Detach()
		a.setState(StateSESSIONACTIVE, sid)
		writeFail(rw, err.Error(), http.StatusInternalServerError)
		return
	}
	a.overlay.ShowStoppedToast()
	_ = a.overlay.Detach()
	a.setState(StateSESSIONACTIVE, sid)
	writeOK(rw, map[string]any{"status": "ok", "sessionId": sid})
}
